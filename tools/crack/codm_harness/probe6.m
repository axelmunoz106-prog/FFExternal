#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <signal.h>
#import <arpa/inet.h>
#import <netdb.h>
#import <sys/socket.h>

static void P(const char *f, ...) {
    va_list a; va_start(a, f); vfprintf(stderr, f, a); fprintf(stderr, "\n"); fflush(stderr); va_end(a);
}

/* ---- interpose de red ---- */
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
    int r = real_connect(fd, sa, len);
    P("NET connect fd=%d %s -> %d", fd, buf, r);
    return r;
}
__attribute__((used)) static struct { const void *repl; const void *orig; } interposers[]
    __attribute__((section("__DATA,__interpose"))) = {
    { (const void *)my_getaddrinfo, (const void *)getaddrinfo },
    { (const void *)my_connect, (const void *)connect },
};

static unsigned long g_base;
static void crash_handler(int sig, siginfo_t *si, void *ctx) {
    ucontext_t *uc = (ucontext_t *)ctx;
    P("CRASH sig=%d addr=%p pc=anubis+0x%lx lr=anubis+0x%lx", sig, si->si_addr,
      (unsigned long)(uc->uc_mcontext->__ss.__pc - g_base),
      (unsigned long)(uc->uc_mcontext->__ss.__lr - g_base));
    _exit(128 + sig);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        setvbuf(stderr, NULL, _IONBF, 0);
        struct sigaction sa = {0};
        sa.sa_sigaction = crash_handler; sa.sa_flags = SA_SIGINFO | SA_NODEFER;
        sigemptyset(&sa.sa_mask);
        sigaction(SIGSEGV, &sa, NULL); sigaction(SIGBUS, &sa, NULL); sigaction(SIGABRT, &sa, NULL);
        real_getaddrinfo = getaddrinfo;
        real_connect = connect;
        void *h = dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL);
        P("dlopen %p err=%s", h, dlerror());
        if (!h) return 1;
        Dl_info info;
        dladdr((void *)objc_getClass("FKGNASNT"), &info);
        g_base = (unsigned long)info.dli_fbase;
        P("base=%p", info.dli_fbase);

        for (int i = 0; i < 10; i++) @autoreleasepool { [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]]; }

        MTKView *mv = [[MTKView alloc] initWithFrame:CGRectMake(0, 0, 390, 844) device:MTLCreateSystemDefaultDevice()];
        id renderer = nil;
        @try { renderer = [[objc_getClass("MKTRenderer") alloc] initWithView:mv]; P("renderer=%p", renderer); }
        @catch (NSException *e) { P("renderer EXC %s", e.description.UTF8String); }

        Class cls = objc_getClass("FKGNASNT");
        id obj = nil;
        if (cls) {
            [(id)cls class];
            obj = [[cls alloc] init];
            P("obj=%p", obj);
            @try { if ([obj respondsToSelector:sel_registerName("entry")]) { P("call entry"); ((void(*)(id, SEL))objc_msgSend)(obj, sel_registerName("entry")); P("  ok"); } }
            @catch (NSException *e) { P("EXC %s", e.description.UTF8String); }
        }
        Class rcls = objc_getClass("RMTSwapper");
        id r = nil;
        @try { r = [[rcls alloc] initWithFrame:CGRectMake(0, 0, 390, 844)]; P("r=%p", r); } @catch (NSException *e) { P("init EXC %s", e.description.UTF8String); }
        if (r && renderer) {
            SEL setR = sel_registerName("setRenderer:");
            @try { ((void(*)(id, SEL, id))objc_msgSend)(r, setR, renderer); } @catch (NSException *e) { P("EXC %s", e.description.UTF8String); }
        }
        SEL sels[] = { sel_registerName("setup"), sel_registerName("setupUI") };
        for (int i = 0; i < 2; i++) {
            @try { if (r && [r respondsToSelector:sels[i]]) { P("call %s", sel_getName(sels[i])); ((void(*)(id, SEL))objc_msgSend)(r, sels[i]); P("  ok"); } }
            @catch (NSException *e) { P("EXC %s", e.description.UTF8String); }
        }
        for (int i = 0; i < 100; i++) @autoreleasepool { [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]]; }
        P("done");
    }
    return 0;
}
