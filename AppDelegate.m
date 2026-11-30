#import "AppDelegate.h"
#import "FFUI.h"
#import "FFLog.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)opts {
    FFLog(@"didFinishLaunching");
    @try {
        self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        FFLog(@"janela criada");
        self.window.rootViewController = [FFRootViewController new];
        FFLog(@"rootViewController instanciado");
        [self.window makeKeyAndVisible];
        FFLog(@"janela visivel");
    } @catch (NSException *e) {
        FFLog(@"EXC didFinishLaunching: %@ | %@", e.name, e.reason);
    }
    return YES;
}

- (BOOL)application:(UIApplication *)app supportedInterfaceOrientationsForWindow:(UIWindow *)w {
    return UIInterfaceOrientationMaskLandscape;
}
@end
