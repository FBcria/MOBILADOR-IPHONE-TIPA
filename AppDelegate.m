#import "AppDelegate.h"
#import "FFUI.h"
#import "FFCore.h"
#import "FFLog.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    FFLog(@"didFinishLaunching");
    @try {
        self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        self.window.rootViewController = [FFRootViewController new];
        [self.window makeKeyAndVisible];
        FFLog(@"janela visivel");
    } @catch (NSException *e) {
        FFLog(@"EXC didFinishLaunching: %@", e.reason);
    }
    return YES;
}

- (BOOL)application:(UIApplication *)app supportedInterfaceOrientationsForWindow:(UIWindow *)w {
    return [FFOrientation mask];
}
@end
