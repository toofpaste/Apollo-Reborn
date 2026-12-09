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
    }
    return 0;
}
