#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <signal.h>
#import <unistd.h>
#import <sys/wait.h>
#import <arpa/inet.h>
#import <netdb.h>
#import <sys/socket.h>

static void P(const char *f, ...) {
    va_list a; va_start(a, f); vfprintf(stderr, f, a); fprintf(stderr, "\n"); fflush(stderr); va_end(a);
}

static int (*real_getaddrinfo)(const char *, const char *, const struct addrinfo *, struct addrinfo **);
static int (*real_connect)(int, const struct sockaddr *, socklen_t);
static int my_getaddrinfo(const char *host, const char *serv, const struct addrinfo *hints, struct addrinfo **res) {
    P("NET getaddrinfo(%s, %s)", host ? host : "(null)", serv ? serv : "(null)");
    return real_getaddrinfo(host, serv, hints, res);
}
static int my_connect(int fd, const struct sockaddr *sa, socklen_t len) {
    char buf[256] = "?";
    if (sa && sa->sa_family == AF_INET) {
        struct sockaddr_in *s4 = (struct sockaddr_in *)sa;
        snprintf(buf, sizeof buf, "%s:%d", inet_ntoa(s4->sin_addr), ntohs(s4->sin_port));
    } else if (sa && sa->sa_family == AF_INET6) {
        struct sockaddr_in6 *s6 = (struct sockaddr_in6 *)sa;
        inet_ntop(AF_INET6, &s6->sin6_addr, buf, sizeof buf);
        snprintf(buf + strlen(buf), sizeof buf - strlen(buf), ":%d", ntohs(s6->sin6_port));
    }
    P("NET connect %s", buf);
    return real_connect(fd, sa, len);
}
__attribute__((used)) static struct { const void *repl; const void *orig; } interposers[]
    __attribute__((section("__DATA,__interpose"))) = {
    { (const void *)my_getaddrinfo, (const void *)getaddrinfo },
    { (const void *)my_connect, (const void *)connect },
};

static void alrm(int s) { (void)s; _exit(42); }

int main(int argc, char **argv) {
    @autoreleasepool {
        setvbuf(stderr, NULL, _IONBF, 0);
        real_getaddrinfo = getaddrinfo;
        real_connect = connect;
        void *h = dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL);
        P("dlopen %p err=%s", h, dlerror());
        if (!h) return 1;
        Dl_info info;
        dladdr((void *)objc_getClass("FKGNASNT"), &info);
        unsigned long base = (unsigned long)info.dli_fbase;

        MTKView *mv = [[MTKView alloc] initWithFrame:CGRectMake(0, 0, 390, 844) device:MTLCreateSystemDefaultDevice()];
        id renderer = nil;
        @try { renderer = [[objc_getClass("MKTRenderer") alloc] initWithView:mv]; } @catch (NSException *e) { }
        Class cls = objc_getClass("FKGNASNT");
        id obj = nil;
        if (cls) {
            [(id)cls class];
            @try { obj = [[cls alloc] init]; ((void(*)(id, SEL))objc_msgSend)(obj, sel_registerName("entry")); } @catch (NSException *e) { }
        }
        @try {
            id r = [[objc_getClass("RMTSwapper") alloc] initWithFrame:CGRectMake(0, 0, 390, 844)];
            if (renderer) ((void(*)(id, SEL, id))objc_msgSend)(r, sel_registerName("setRenderer:"), renderer);
            ((void(*)(id, SEL))objc_msgSend)(r, sel_registerName("setup"));
            ((void(*)(id, SEL))objc_msgSend)(r, sel_registerName("setupUI"));
        } @catch (NSException *e) { }
        P("init listo base=%p obj=%p", (void *)base, obj);

        FILE *f = fopen(argv[2], "r");
        if (!f) { P("sin lista"); return 1; }
        unsigned long addr;
        while (fscanf(f, "%lx", &addr) == 1) {
            for (int pass = 0; pass < 2; pass++) {
                void *arg = pass == 0 ? (void *)obj : NULL;
                fflush(stderr);
                pid_t pid = fork();
                if (pid == 0) {
                    signal(SIGALRM, alrm);
                    alarm(4);
                    P("TRY %#lx pass=%d", addr, pass);
                    void (*fn)(void *, void *, void *, void *) = (void (*)(void *, void *, void *, void *))(base + addr);
                    @try { fn(arg, NULL, NULL, NULL); P("RET %#lx pass=%d", addr, pass); }
                    @catch (NSException *e) { P("EXC %#lx pass=%d %s", addr, pass, e.description.UTF8String); }
                    _exit(0);
                }
                int st = 0;
                waitpid(pid, &st, 0);
                if (WIFSIGNALED(st)) P("END %#lx pass=%d sig=%d", addr, pass, WTERMSIG(st));
                else P("END %#lx pass=%d code=%d", addr, pass, WEXITSTATUS(st));
            }
        }
        fclose(f);
        P("fin");
    }
    return 0;
}
