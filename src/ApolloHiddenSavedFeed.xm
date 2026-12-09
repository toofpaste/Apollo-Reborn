#import "ApolloHiddenSaved.h"
#import "ApolloUpvotedPostsFeed.h"
#import "ApolloAccountCredentials.h"
#import "ApolloClasses.h"
#import "ApolloSwiftRuntime.h"
#import "Tweak.h"

@interface RDKPagination (ApolloHiddenSavedPage)
@property(nonatomic) unsigned long long limit;
@property(nonatomic, copy) NSString *after;
+ (instancetype)paginationWithLimit:(unsigned long long)limit;
@end

typedef void (^ListingCompletion)(NSArray *, RDKPagination *, NSError *);
static char folderKey;
static NSString *const folderTitle = @"Hidden Saved";

// Each private feed has its own local listing and cursor. Apollo still owns
// post layout, gestures, media playback, navigation and appearance changes.
@interface ApolloHiddenSavedListing : NSObject
@property(nonatomic, weak) UIViewController *feed;
@property(nonatomic, copy) NSString *account;
@property(nonatomic, copy) NSArray<NSString *> *order;
@property(nonatomic) BOOL locked;
@property(nonatomic) NSUInteger generation;
@property(nonatomic, strong) UIBarButtonItem *editButton;
@end

static NSMapTable<NSString *, ApolloHiddenSavedListing *> *folders;

static NSArray<NSString *> *SavedOrder(NSString *account) {
    NSMutableOrderedSet *ids = [NSMutableOrderedSet orderedSet];
    for (NSDictionary *row in ApolloHiddenSavedRead(account)) {
        NSString *identifier = row[@"id"];
        if ([identifier isKindOfClass:NSString.class] && identifier.length)
            [ids addObject:[@"t3_" stringByAppendingString:identifier]];
    }
    return ids.array;
}

@implementation ApolloHiddenSavedListing
- (BOOL)available {
    return !self.locked && self.feed && [self.account isEqualToString:ApolloActiveAccountUsername().lowercaseString];
}

- (void)lock {
    self.locked = YES;
    self.order = nil;
    self.feed.viewIfLoaded.hidden = YES;
    UINavigationController *nav = self.feed.navigationController;
    NSUInteger index = [nav.viewControllers indexOfObjectIdenticalTo:self.feed];
    if (nav && index != NSNotFound && index > 0)
        [nav popToViewController:nav.viewControllers[index - 1] animated:NO];
}

- (void)lockForNotification:(NSNotification *)notification {
    [self lock];
}

- (void)edit {
    if (![self available]) return;
    ApolloHiddenSavedEditor *editor = [ApolloHiddenSavedEditor new];
    editor.account = self.account;
    [self.feed.navigationController pushViewController:editor animated:YES];
}

- (void)loadPage:(RDKClient *)client start:(NSUInteger)start size:(NSUInteger)size
      completion:(ListingCompletion)completion {
    NSArray *order = self.order;
    if (start >= order.count) {
        completion(@[], nil, nil);
        if (!start) ApolloPostsFeedRedrawInPlace(self.feed, nil);
        return;
    }
    NSRange range = NSMakeRange(start, MIN(size, order.count - start));
    NSArray *names = [order subarrayWithRange:range];
    NSUInteger generation = self.generation;
    [client thingsByFullNames:names completion:^(NSArray *things, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (![self available] || self.generation != generation) {
                completion(nil, nil, [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil]);
                return;
            }
            if (error) { completion(nil, nil, error); return; }
            NSMutableDictionary *byName = [NSMutableDictionary dictionary];
            for (RDKLink *link in things) {
                if ([(id)link isKindOfClass:ApolloClassRDKLink] && link.fullName) byName[link.fullName] = link;
            }
            NSMutableArray *posts = [NSMutableArray array];
            for (NSString *name in names) {
                if (byName[name]) [posts addObject:byName[name]];
            }
            RDKPagination *next = nil;
            if (NSMaxRange(range) < order.count) {
                // Deleted or inaccessible posts can occupy a whole page.
                if (!posts.count) {
                    [self loadPage:client start:NSMaxRange(range) size:size completion:completion];
                    return;
                }
                next = [ApolloClassRDKPagination paginationWithLimit:size];
                next.after = names.lastObject;
            }
            completion(posts, next, nil);
        });
    }];
}
@end

UIViewController *ApolloMakeHiddenSavedFeed(NSString *account) {
    if (!account.length || ![account isEqualToString:ApolloActiveAccountUsername().lowercaseString]) return nil;
    static NSUInteger sequence;
    NSString *key = [NSString stringWithFormat:@"~hs%lx", (unsigned long)++sequence];
    UIViewController *feed = ApolloMakeUpvotedPostsFeed(key);
    if (!feed) return nil;
    ApolloHiddenSavedListing *folder = [ApolloHiddenSavedListing new];
    folder.feed = feed;
    folder.account = account;
    folder.editButton = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemEdit
                                                                      target:folder action:@selector(edit)];
    if (!folders) folders = [NSMapTable strongToWeakObjectsMapTable];
    [folders setObject:folder forKey:key];
    objc_setAssociatedObject(feed, &folderKey, folder, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(feed.navigationItem, &folderKey, folder, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    feed.title = folderTitle;
    feed.navigationItem.rightBarButtonItems = @[folder.editButton];
    for (NSString *notification in @[UIApplicationWillResignActiveNotification, @"com.christianselig.RedditAccountChanged"]) {
        [NSNotificationCenter.defaultCenter addObserver:folder selector:@selector(lockForNotification:) name:notification object:nil];
    }
    return feed;
}

BOOL ApolloIsHiddenSavedFeed(id controller) {
    return objc_getAssociatedObject(controller, &folderKey) != nil;
}

%hook RDKClient
- (id)upvotedLinksForUser:(id)user pagination:(RDKPagination *)pagination completion:(ListingCompletion)completion {
    if (![user isKindOfClass:NSString.class] || ![user hasPrefix:@"~hs"]) return %orig;
    dispatch_async(dispatch_get_main_queue(), ^{
        ApolloHiddenSavedListing *folder = [folders objectForKey:user];
        if (!completion) return;
        if (![folder available]) {
            completion(nil, nil, [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil]);
            return;
        }
        NSUInteger start = 0;
        if (pagination.after.length) {
            NSUInteger cursor = [folder.order indexOfObject:pagination.after];
            start = cursor == NSNotFound ? folder.order.count : cursor + 1;
        } else {
            folder.generation++;
            folder.order = SavedOrder(folder.account);
        }
        NSUInteger size = pagination.limit ? MIN(pagination.limit, 100ULL) : 25;
        [folder loadPage:(RDKClient *)self start:start size:size completion:completion];
    });
    return nil;
}
%end

%hook _TtC6Apollo19PostsViewController
- (void)viewWillAppear:(BOOL)animated {
    %orig;
    ApolloHiddenSavedListing *folder = objc_getAssociatedObject(self, &folderKey);
    if (!folder) return;
    if (![folder available]) { [folder lock]; return; }
    if (folder.order && ![folder.order isEqualToArray:SavedOrder(folder.account)]) {
        UIRefreshControl *refresh = ApolloObjectIvar(self, "refreshControl");
        [refresh beginRefreshing];
        [refresh sendActionsForControlEvents:UIControlEventValueChanged];
    }
}
%end

// The profile listing rewrites its navigation item as each page arrives.
%hook UINavigationItem
- (void)setTitle:(NSString *)title {
    %orig(objc_getAssociatedObject(self, &folderKey) ? folderTitle : title);
}
- (void)setRightBarButtonItems:(NSArray *)items animated:(BOOL)animated {
    ApolloHiddenSavedListing *folder = objc_getAssociatedObject(self, &folderKey);
    if (!folder) { %orig; return; }
    if (![self.rightBarButtonItems isEqualToArray:@[folder.editButton]]) %orig(@[folder.editButton], animated);
}
- (void)setRightBarButtonItem:(UIBarButtonItem *)item animated:(BOOL)animated {
    ApolloHiddenSavedListing *folder = objc_getAssociatedObject(self, &folderKey);
    if (!folder) { %orig; return; }
    [self setRightBarButtonItems:@[folder.editButton] animated:animated];
}
%end
