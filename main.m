#import <UIKit/UIKit.h>
#import "AppDelegate.h"
#import "FFLog.h"

static void ffHandler(NSException *e) {
    FFLog(@"UNCAUGHT: %@ | %@", e.name, e.reason);
    FFLog(@"%@", [e.callStackSymbols componentsJoinedByString:@"\n"]);
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        FFLog(@"=== launch === path=%@", FFLogPath());
        NSSetUncaughtExceptionHandler(&ffHandler);
        FFLog(@"entrando em UIApplicationMain");
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
