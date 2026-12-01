#import <UIKit/UIKit.h>
#import <signal.h>
#import <fcntl.h>
#import <unistd.h>
#import <string.h>
#import <stdio.h>
#import "AppDelegate.h"
#import "FFLog.h"

static char gLogPathBuf[512];
static const char *gLogPath = NULL;

/* Handler async-signal-safe: so open/write/close. */
static void ffSignal(int sig) {
    char buf[96];
    int n = snprintf(buf, sizeof(buf), "[SIGNAL] sinal %d\n", sig);
    if (gLogPath && n > 0) {
        int fd = open(gLogPath, O_WRONLY | O_APPEND | O_CREAT, 0644);
        if (fd >= 0) { ssize_t w = write(fd, buf, (size_t)n); (void)w; close(fd); }
    }
    signal(sig, SIG_DFL);
    raise(sig);
}

static void ffHandler(NSException *e) {
    FFLog(@"UNCAUGHT: %@ | %@", e.name, e.reason);
    FFLog(@"%@", [e.callStackSymbols componentsJoinedByString:@"\n"]);
}

static void ffInstallSignals(void) {
    int sigs[] = { SIGSEGV, SIGBUS, SIGABRT, SIGILL, SIGFPE, SIGTRAP };
    for (unsigned i = 0; i < sizeof(sigs) / sizeof(sigs[0]); i++) signal(sigs[i], ffSignal);
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        NSString *p = FFLogPath();
        strncpy(gLogPathBuf, [p fileSystemRepresentation], sizeof(gLogPathBuf) - 1);
        gLogPath = gLogPathBuf;

        FFLog(@"=== launch === path=%@", p);
        NSSetUncaughtExceptionHandler(&ffHandler);
        ffInstallSignals();
        FFLog(@"entrando em UIApplicationMain");
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
