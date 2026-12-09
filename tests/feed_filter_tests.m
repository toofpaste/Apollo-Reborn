#import <Foundation/Foundation.h>
#import "ApolloFeedFilter.h"
#include <assert.h>

int main(void) {
    @autoreleasepool {
        ApolloFeedFilter *otherFeed = [ApolloFeedFilter new];
        ApolloFeedFilter *hidden = [otherFeed hidingSeenIDs:@[@"read"]];
        ApolloFeedFilter *both = [[hidden hidingSeenIDs:@[@"later"]] togglingMode:ApolloFeedHideNSFW];
        assert([both hidesPost:@"t3_read" nsfw:NO]);
        assert([both hidesPost:@"later" nsfw:NO]);
        assert([both hidesPost:@"t3_new" nsfw:YES]);
        assert(![both hidesPost:@"t3_new" nsfw:NO]);
        assert(![otherFeed hidesPost:@"t3_read" nsfw:YES]);

        ApolloFeedFilter *only = [both togglingMode:ApolloFeedOnlyNSFW];
        assert([only hidesPost:@"t3_new" nsfw:NO]);
        assert(![only hidesPost:@"t3_new" nsfw:YES]);
        assert([only hidesPost:@"t3_read" nsfw:YES]);
        ApolloFeedFilter *restored = [only unhidingSeen];
        assert(![restored hidesPost:@"t3_read" nsfw:YES]);
        assert([restored hidesPost:@"t3_read" nsfw:NO]);
        assert(![[restored togglingMode:ApolloFeedOnlyNSFW] hidesPost:@"t3_read" nsfw:NO]);
        assert(![[both togglingMode:ApolloFeedHideNSFW] hidesPost:@"t3_new" nsfw:YES]);
        assert(![hidden hidesPost:@"later" nsfw:NO]); // Layout workers may still hold the earlier snapshot.

        NSString *suite = NSUUID.UUID.UUIDString;
        NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
        NSDate *first = [NSDate dateWithTimeIntervalSince1970:10000];
        assert(ApolloFeedModeOnOpen(defaults, first) == ApolloFeedHideNSFW);
        ApolloFeedRememberMode(defaults, ApolloFeedAllContent);
        NSDate *reopened = [first dateByAddingTimeInterval:1799];
        NSUserDefaults *relaunch = [[NSUserDefaults alloc] initWithSuiteName:suite];
        assert(ApolloFeedModeOnOpen(relaunch, reopened) == ApolloFeedAllContent);
        ApolloFeedRememberMode(relaunch, ApolloFeedOnlyNSFW);
        reopened = [reopened dateByAddingTimeInterval:1799];
        assert(ApolloFeedModeOnOpen(relaunch, reopened) == ApolloFeedOnlyNSFW);
        reopened = [reopened dateByAddingTimeInterval:1800];
        assert(ApolloFeedModeOnOpen(relaunch, reopened) == ApolloFeedHideNSFW);
        ApolloFeedRememberMode(relaunch, ApolloFeedAllContent);
        assert(ApolloFeedModeOnOpen(relaunch, [reopened dateByAddingTimeInterval:7200]) == ApolloFeedHideNSFW);
        [defaults removePersistentDomainForName:suite];
    }
    return 0;
}
