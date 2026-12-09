#import "ApolloFeedFilter.h"

@implementation ApolloFeedFilter

- (instancetype)initWithMode:(ApolloFeedContentMode)mode seenIDs:(NSSet<NSString *> *)seenIDs {
    if ((self = [super init])) {
        _mode = mode;
        _seenIDs = [seenIDs copy];
    }
    return self;
}

- (instancetype)init {
    return [self initWithMode:ApolloFeedAllContent seenIDs:[NSSet set]];
}

- (instancetype)hidingSeenIDs:(NSArray<NSString *> *)identifiers {
    return [[ApolloFeedFilter alloc] initWithMode:_mode seenIDs:[_seenIDs setByAddingObjectsFromArray:identifiers]];
}

- (instancetype)unhidingSeen {
    return [[ApolloFeedFilter alloc] initWithMode:_mode seenIDs:[NSSet set]];
}

- (instancetype)togglingMode:(ApolloFeedContentMode)mode {
    return [[ApolloFeedFilter alloc] initWithMode:(_mode == mode ? ApolloFeedAllContent : mode) seenIDs:_seenIDs];
}

- (BOOL)hidesPost:(NSString *)fullName nsfw:(BOOL)nsfw {
    if ((_mode == ApolloFeedHideNSFW && nsfw) || (_mode == ApolloFeedOnlyNSFW && !nsfw)) return YES;
    if (!_seenIDs.count || !fullName.length) return NO;
    if ([_seenIDs containsObject:fullName]) return YES;
    return [fullName hasPrefix:@"t3_"] && [_seenIDs containsObject:[fullName substringFromIndex:3]];
}
@end
