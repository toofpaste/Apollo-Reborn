#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, ApolloFeedContentMode) {
    ApolloFeedAllContent,
    ApolloFeedHideNSFW,
    ApolloFeedOnlyNSFW
};

// An immutable snapshot shared by the menu and Texture's layout workers.
@interface ApolloFeedFilter : NSObject
@property (nonatomic, readonly) ApolloFeedContentMode mode;
@property (nonatomic, copy, readonly) NSSet<NSString *> *seenIDs;
- (instancetype)hidingSeenIDs:(NSArray<NSString *> *)identifiers;
- (instancetype)unhidingSeen;
- (instancetype)withMode:(ApolloFeedContentMode)mode;
- (instancetype)togglingMode:(ApolloFeedContentMode)mode;
- (BOOL)hidesPost:(NSString *)fullName nsfw:(BOOL)nsfw;
@end

// The timestamp belongs to the last foreground opening, including a cold launch.
// Selecting a mode during that visit does not extend the interval.
FOUNDATION_EXPORT ApolloFeedContentMode ApolloFeedModeOnOpen(NSUserDefaults *defaults, NSDate *now);
FOUNDATION_EXPORT void ApolloFeedRememberMode(NSUserDefaults *defaults, ApolloFeedContentMode mode);

// Return the snapshot installed on this table, or its newly constructed cell
// when Texture measures a cell before assigning its owningNode.
FOUNDATION_EXPORT ApolloFeedFilter *ApolloCurrentFeedFilter(id node);
