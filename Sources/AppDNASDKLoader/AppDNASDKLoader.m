// AppDNASDKLoader.m
//
// The launch-time hook that installs AppDNA's notification delegate proxy.
//
// `+load` runs before `main`, when UIApplication does not exist yet, so it NEVER touches
// UNUserNotificationCenter. It only registers an observer for UIApplicationDidFinishLaunchingNotification
// (posted after `application(_:didFinishLaunchingWithOptions:)` returns — the same moment RNFirebase and
// notifee install theirs). When it fires, the Swift side is reached through the ObjC runtime by NAME
// (`AppDNANotificationBootstrap`, `+handleLaunchNotification:`), so there is no compile-time dependency
// in either direction.
//
// It also registers the background upload's launch handler, because iOS answers a bad registration with an
// Objective-C exception, which only Objective-C can catch.
//
// Shipped as a `.m` with NO public header: nothing here is exposed to host code. `+load` is inert under XCTest.
//
// © 2026 AppDNA AI, Inc.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <BackgroundTasks/BackgroundTasks.h>

@interface AppDNASDKLoader : NSObject
+ (NSNumber *)observerRegistered;
+ (id)registerTask:(NSString *)identifier handler:(void (^)(BGTask *))handler;
@end

static BOOL AppDNASDKLoaderObserverRegistered = NO;
static id AppDNASDKLoaderObserverToken = nil;

@implementation AppDNASDKLoader

+ (void)load {
    // Hostless unit tests call the bootstrap directly with an injected notification-centre slot.
    if ([[[NSProcessInfo processInfo] environment] objectForKey:@"XCTestConfigurationFilePath"] != nil) {
        return;
    }
    AppDNASDKLoaderObserverToken = [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidFinishLaunchingNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *note) {
        if (AppDNASDKLoaderObserverToken != nil) {
            [[NSNotificationCenter defaultCenter] removeObserver:AppDNASDKLoaderObserverToken];
            AppDNASDKLoaderObserverToken = nil;
        }
        Class bootstrap = NSClassFromString(@"AppDNANotificationBootstrap");
        SEL selector = NSSelectorFromString(@"handleLaunchNotification:");
        if (bootstrap != Nil && [bootstrap respondsToSelector:selector]) {
            void (*invoke)(id, SEL, NSNotification *) =
                (void (*)(id, SEL, NSNotification *))[bootstrap methodForSelector:selector];
            invoke(bootstrap, selector, note);
        }
    }];
    AppDNASDKLoaderObserverRegistered = YES;
}

/// Read by the Swift side through `NSClassFromString` + `perform` (an object return, so it is safe
/// through `perform(_:)`; a BOOL return would not be). Class and selector names survive symbol
/// stripping, unlike a C global read with `dlsym`.
+ (NSNumber *)observerRegistered {
    return AppDNASDKLoaderObserverRegistered ? @YES : @NO;
}

/// Registers a background task's launch handler and answers what iOS did with it: @YES (accepted), @NO (refused: the
/// identifier is not in Info.plist), or the reason as an NSString when iOS RAISED. iOS raises for a registration it
/// considers too late or a second one for the same identifier, and Swift cannot catch an Objective-C exception: this
/// is the one place that can. Called by name from `BackgroundUploader`, as `observerRegistered` is.
+ (id)registerTask:(NSString *)identifier handler:(void (^)(BGTask *))handler {
    @try {
        BOOL accepted = [BGTaskScheduler.sharedScheduler registerForTaskWithIdentifier:identifier
                                                                            usingQueue:nil
                                                                         launchHandler:handler];
        return accepted ? @YES : @NO;
    } @catch (NSException *exception) {
        return exception.reason ?: exception.name;
    }
}

@end
