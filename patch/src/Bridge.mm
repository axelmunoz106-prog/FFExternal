//
//  Bridge.mm
//  FFExternalPatch
//

#import "Bridge.h"

#import <arpa/inet.h>
#import <netinet/in.h>
#import <pthread.h>
#import <signal.h>
#import <sys/socket.h>
#import <unistd.h>

@interface FEBridge ()
- (nullable NSDictionary *)replyForMessage:(NSDictionary *)message;
- (void)sendObject:(NSDictionary *)message toFD:(int)fd;
- (void)removeClient:(id)client;
@end

@interface FEClient : NSObject
@property (nonatomic, readonly) int fd;
@property (nonatomic, weak, readonly) FEBridge *bridge;
- (instancetype)initWithFD:(int)fd bridge:(FEBridge *)bridge;
- (void)run;
@end

static void *FEClientMain(void *arg) {
    @autoreleasepool {
        FEClient *client = (__bridge_transfer FEClient *)arg;
        [client run];
    }
    return NULL;
}

@implementation FEClient

- (instancetype)initWithFD:(int)fd bridge:(FEBridge *)bridge {
    if ((self = [super init])) {
        _fd = fd;
        _bridge = bridge;
    }
    return self;
}

- (void)run {
    NSMutableData *buffer = [NSMutableData data];
    char chunk[2048];

    while (YES) {
        ssize_t n = recv(_fd, chunk, sizeof(chunk), 0);
        if (n <= 0) break;
        [buffer appendBytes:chunk length:(NSUInteger)n];

        const char *bytes = (const char *)buffer.bytes;
        NSUInteger length = buffer.length;
        NSUInteger start = 0;
        for (NSUInteger i = 0; i < length; i++) {
            if (bytes[i] != '\n') continue;
            NSData *line = [buffer subdataWithRange:NSMakeRange(start, i - start)];
            start = i + 1;
            [self handleLine:line];
        }
        if (start > 0) {
            [buffer replaceBytesInRange:NSMakeRange(0, start) withBytes:NULL length:0];
        }
    }

    close(_fd);
    [[self bridge] removeClient:self];
}

- (void)handleLine:(NSData *)line {
    if (line.length == 0) return;
    id object = [NSJSONSerialization JSONObjectWithData:line options:0 error:NULL];
    if (![object isKindOfClass:[NSDictionary class]]) return;

    FEBridge *bridge = self.bridge;
    if (!bridge) return;

    NSDictionary *reply = [bridge replyForMessage:object];
    if (reply) [bridge sendObject:reply toFD:self.fd];
}

@end

@implementation FEBridge {
    int _listenFD;
    BOOL _running;
    NSMutableArray<FEClient *> *_clients;
    FEMessageHandler _handler;
}

+ (instancetype)shared {
    static FEBridge *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[FEBridge alloc] init];
    });
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) {
        _listenFD = -1;
        _clients = [NSMutableArray array];
    }
    return self;
}

- (void)startWithPort:(uint16_t)port handler:(FEMessageHandler)handler {
    @synchronized (self) {
        _handler = [handler copy];
        if (_running) return;
        _running = YES;
    }
    signal(SIGPIPE, SIG_IGN);

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [self acceptLoopOnPort:port];
    });
}

- (void)acceptLoopOnPort:(uint16_t)port {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) {
        _running = NO;
        return;
    }

    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));

    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);

    if (bind(fd, (struct sockaddr *)&addr, sizeof(addr)) != 0 || listen(fd, 8) != 0) {
        close(fd);
        _running = NO;
        return;
    }

    _listenFD = fd;
    while (_running) {
        int clientFD = accept(fd, NULL, NULL);
        if (clientFD < 0) {
            usleep(50 * 1000);
            continue;
        }
        FEClient *client = [[FEClient alloc] initWithFD:clientFD bridge:self];
        @synchronized (_clients) {
            [_clients addObject:client];
        }
        pthread_t thread;
        pthread_create(&thread, NULL, FEClientMain, (__bridge_retained void *)client);
        pthread_detach(thread);
    }

    close(fd);
    _listenFD = -1;
}

- (NSDictionary *)replyForMessage:(NSDictionary *)message {
    FEMessageHandler handler;
    @synchronized (self) {
        handler = _handler;
    }
    return handler ? handler(message) : nil;
}

- (void)sendObject:(NSDictionary *)message toFD:(int)fd {
    NSData *data = [NSJSONSerialization dataWithJSONObject:message options:0 error:NULL];
    if (!data) return;

    NSMutableData *line = [data mutableCopy];
    [line appendBytes:"\n" length:1];

    const uint8_t *bytes = (const uint8_t *)line.bytes;
    size_t remaining = line.length;
    while (remaining > 0) {
        ssize_t sent = send(fd, bytes, remaining, 0);
        if (sent <= 0) break;
        bytes += sent;
        remaining -= (size_t)sent;
    }
}

- (void)sendToAll:(NSDictionary *)message {
    NSArray<FEClient *> *clients;
    @synchronized (_clients) {
        clients = [_clients copy];
    }
    for (FEClient *client in clients) {
        [self sendObject:message toFD:client.fd];
    }
}

- (void)broadcastState:(NSArray<NSString *> *)activeIdentifiers {
    [self sendToAll:@{@"t": @"state", @"on": activeIdentifiers ?: @[]}];
}

- (void)removeClient:(id)client {
    @synchronized (_clients) {
        [_clients removeObject:client];
    }
}

- (void)stop {
    _running = NO;
    if (_listenFD >= 0) {
        shutdown(_listenFD, SHUT_RDWR);
    }
    NSArray<FEClient *> *clients;
    @synchronized (_clients) {
        clients = [_clients copy];
    }
    for (FEClient *client in clients) {
        shutdown(client.fd, SHUT_RDWR);
    }
}

@end
