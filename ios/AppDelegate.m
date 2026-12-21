#import "AppDelegate.h"
#import "Dashboard.h"

@implementation AppDelegate

@synthesize window = _window;

- (BOOL)application:(UIApplication *)application
    didFinishLaunchingWithOptions:(NSDictionary *)options
{
    self.window = [[[UIWindow alloc]
        initWithFrame:[[UIScreen mainScreen] bounds]]
        autorelease];

    self.window.backgroundColor = [UIColor blackColor];

    Dashboard *dashboard =
        [[[Dashboard alloc] init] autorelease];

    self.window.rootViewController = dashboard;

    [self.window makeKeyAndVisible];

    [application setStatusBarHidden:YES
                       withAnimation:UIStatusBarAnimationNone];

    application.idleTimerDisabled = YES;

    return YES;
}

- (void)applicationWillResignActive:(UIApplication *)application
{
    application.idleTimerDisabled = NO;
}

- (void)applicationDidBecomeActive:(UIApplication *)application
{
    application.idleTimerDisabled = YES;
}

- (void)dealloc
{
    [_window release];
    [super dealloc];
}

@end
