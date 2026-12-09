#import <UIKit/UIKit.h>
#import "ApolloAccountCredentials.h"
#import "ApolloClasses.h"
#import "ApolloCommon.h"
#import "ApolloSwiftRuntime.h"
#import "ApolloToast.h"

extern NSInteger ApolloPostsTypeTagFromViewController(UIViewController *controller);

@interface RDKLink : NSObject
@property(nonatomic, readonly) NSString *fullName;
- (BOOL)upvoted;
@end

@interface RDKClient : NSObject
- (id)revokeVote:(RDKLink *)link completion:(void (^)(NSError *error))completion;
@end

@interface UITableView (ApolloBatchUnvote)
- (id)nodeForRowAtIndexPath:(NSIndexPath *)path;
@end

static const NSUInteger kBatchSize = 20;
static char buttonKey;
static RDKClient *runningClient;

static BOOL IsOwnUpvotedFeed(UIViewController *feed) {
    // Tag 2 carries the profile username. Recently Read and Hidden & Deleted
    // also use this tag, with synthetic usernames.
    if (!feed || ApolloPostsTypeTagFromViewController(feed) != 2) return NO;
    NSString *owner = ApolloReadSwiftStringIvar(feed, "currentPostsType");
    return owner.length && [owner.lowercaseString isEqualToString:ApolloActiveAccountUsername().lowercaseString];
}

static NSArray<RDKLink *> *PostsForBatch(UIViewController *feed) {
    // Use the displayed table's coordinate space for both geometry and nodes.
    // Its committed rows can differ from the next page in the controller's links.
    UITableView *table = (UITableView *)ApolloNodeView(ApolloObjectIvar(feed, "tableNode"));
    if (![table isKindOfClass:UITableView.class] || ![table respondsToSelector:@selector(nodeForRowAtIndexPath:)]) return @[];
    NSIndexPath *start = [table.indexPathsForVisibleRows sortedArrayUsingSelector:@selector(compare:)].firstObject;
    if (!start) return @[];
    CGFloat top = table.contentOffset.y + table.adjustedContentInset.top;
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSMutableArray<RDKLink *> *links = [NSMutableArray array];
    for (NSInteger section = start.section; section < table.numberOfSections; section++) {
        NSInteger count = [table numberOfRowsInSection:section];
        for (NSInteger row = section == start.section ? start.row : 0; row < count; row++) {
            NSIndexPath *path = [NSIndexPath indexPathForRow:row inSection:section];
            CGRect rect = [table rectForRowAtIndexPath:path];
            if (rect.size.height <= 0 || CGRectGetMaxY(rect) <= top) continue;
            id node = [table nodeForRowAtIndexPath:path];
            RDKLink *link = ApolloObjectIvar(node, "link");
            if (![link isKindOfClass:ApolloClassRDKLink] || ![link.fullName hasPrefix:@"t3_"] ||
                [seen containsObject:link.fullName]) continue;
            [seen addObject:link.fullName];
            if (link.upvoted) [links addObject:link];
            if (seen.count == kBatchSize) return links;
        }
    }
    return links;
}

static void RevokeNext(UIViewController *feed, RDKClient *client, NSArray<RDKLink *> *links,
                       NSUInteger index, NSUInteger removed, NSError *error) {
    UIBarButtonItem *button = objc_getAssociatedObject(feed, &buttonKey);
    if (client != ApolloActiveAccountClient() || !IsOwnUpvotedFeed(feed)) {
        runningClient = nil;
        button.enabled = YES;
        return;
    }
    // A manual vote while this batch was running may have changed the model.
    while (index < links.count && !links[index].upvoted) index++;
    if (error || index == links.count) {
        runningClient = nil;
        button.enabled = YES;
        UIRefreshControl *refresh = ApolloObjectIvar(feed, "refreshControl");
        if (removed && !refresh.refreshing) {
            [refresh beginRefreshing];
            [refresh sendActionsForControlEvents:UIControlEventValueChanged];
        }
        if (feed.viewIfLoaded.window) {
            NSString *result = [NSString stringWithFormat:@"Removed %lu upvote%@", (unsigned long)removed,
                                removed == 1 ? @"" : @"s"];
            ApolloShowToastWithStyle(result, error.localizedDescription,
                                     error ? ApolloToastStyleError : ApolloToastStyleSuccess, nil);
        }
        return;
    }
    [client revokeVote:links[index] completion:^(NSError *failure) {
        dispatch_async(dispatch_get_main_queue(), ^{
            RevokeNext(feed, client, links, index + 1, removed + (failure ? 0 : 1), failure);
        });
    }];
}

static void StartBatch(UIViewController *feed) {
    if (runningClient || !IsOwnUpvotedFeed(feed)) return;
    RDKClient *client = ApolloActiveAccountClient();
    NSString *owner = ApolloReadSwiftStringIvar(feed, "currentPostsType");
    NSString *username = nil;
    ApolloResolveLiveActiveAccountIdentity(&username);
    if (![owner.lowercaseString isEqualToString:username] ||
        ![client respondsToSelector:@selector(revokeVote:completion:)]) return;
    UIRefreshControl *refresh = ApolloObjectIvar(feed, "refreshControl");
    if (refresh.refreshing) return;
    NSArray *links = PostsForBatch(feed);
    if (!links.count) {
        ApolloShowToastWithStyle(@"No upvotes to remove here", nil, ApolloToastStyleInfo, nil);
        return;
    }
    runningClient = client;
    UIBarButtonItem *button = objc_getAssociatedObject(feed, &buttonKey);
    button.enabled = NO;
    RevokeNext(feed, client, links, 0, 0, nil);
}

static void SyncButton(UIViewController *feed) {
    if (!NSThread.isMainThread) return;
    UIBarButtonItem *button = objc_getAssociatedObject(feed, &buttonKey);
    BOOL show = IsOwnUpvotedFeed(feed);
    if (!show && !button) return;
    UINavigationItem *item = feed.navigationItem;
    NSMutableArray *items = [item.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
    if (show) {
        if (button && [items containsObject:button]) return;
        if (!button) {
            __weak UIViewController *weakFeed = feed;
            UIAction *action = [UIAction actionWithTitle:@"Unvote 20" image:nil identifier:nil
                                                 handler:^(__unused UIAction *sender) { StartBatch(weakFeed); }];
            button = [[UIBarButtonItem alloc] initWithPrimaryAction:action];
            button.accessibilityLabel = @"Remove up to 20 upvotes";
            button.accessibilityHint = @"Starts with the top visible post and continues down the list.";
            objc_setAssociatedObject(feed, &buttonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [items addObject:button];
    } else {
        objc_setAssociatedObject(feed, &buttonKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (![items containsObject:button]) return;
        [items removeObject:button];
    }
    item.rightBarButtonItems = items;
}

@interface _TtC6Apollo19PostsViewController : UIViewController
@end

%hook _TtC6Apollo19PostsViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    SyncButton(self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    // Apollo rebuilds the native bar items when a page arrives.
    SyncButton(self);
}
%end
