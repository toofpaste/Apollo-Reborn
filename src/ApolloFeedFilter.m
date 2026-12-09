#import "ApolloFeedFilter.h"

static NSString *const sessionKey = @"ApolloFeedContentSession";

ApolloFeedContentMode ApolloFeedModeOnOpen(NSUserDefaults *defaults, NSDate *now) {
    NSDictionary *session = [defaults dictionaryForKey:sessionKey];
    NSDate *opened = session[@"opened"];
    NSNumber *stored = session[@"mode"];
    ApolloFeedContentMode mode = ApolloFeedHideNSFW;
    if ([opened isKindOfClass:NSDate.class] && [stored isKindOfClass:NSNumber.class]) {
        NSTimeInterval elapsed = [now timeIntervalSinceDate:opened];
        if (elapsed >= 0 && elapsed < 30 * 60 &&
            stored.integerValue >= ApolloFeedAllContent && stored.integerValue <= ApolloFeedOnlyNSFW)
            mode = (ApolloFeedContentMode)stored.integerValue;
    }
    [defaults setObject:@{@"opened": now, @"mode": @(mode)} forKey:sessionKey];
    return mode;
}

void ApolloFeedRememberMode(NSUserDefaults *defaults, ApolloFeedContentMode mode) {
    NSDate *opened = [defaults dictionaryForKey:sessionKey][@"opened"];
    if ([opened isKindOfClass:NSDate.class])
        [defaults setObject:@{@"opened": opened, @"mode": @(mode)} forKey:sessionKey];
}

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
    return [self withMode:(_mode == mode ? ApolloFeedAllContent : mode)];
}

- (instancetype)withMode:(ApolloFeedContentMode)mode {
    return [[ApolloFeedFilter alloc] initWithMode:mode seenIDs:_seenIDs];
}

- (BOOL)hidesPost:(NSString *)fullName nsfw:(BOOL)nsfw {
    if ((_mode == ApolloFeedHideNSFW && nsfw) || (_mode == ApolloFeedOnlyNSFW && !nsfw)) return YES;
    if (!_seenIDs.count || !fullName.length) return NO;
    if ([_seenIDs containsObject:fullName]) return YES;
    return [fullName hasPrefix:@"t3_"] && [_seenIDs containsObject:[fullName substringFromIndex:3]];
}
@end
