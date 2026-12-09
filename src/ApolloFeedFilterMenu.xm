#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "ApolloCommon.h"
#import "ApolloSwiftRuntime.h"
#import "ApolloFeedFilter.h"
#import "ApolloPostReadState.h"
#import "ApolloSearchVisitRecording.h"
#import "UserDefaultConstants.h"

extern NSInteger ApolloPostsTypeTagFromViewController(UIViewController *);
static char menuKey, filterKey, replacedButtonKey, scrollObservation;
static NSString *const positionKey = @"ApolloFeedFilterButtonPosition";
static ApolloFeedContentMode contentMode = ApolloFeedHideNSFW;
static BOOL needsForegroundOpen = YES;
static NSString *const modeChanged = @"ApolloFeedContentModeChanged";

static void OpenFilterSession(void) {
    if (!needsForegroundOpen) return;
    needsForegroundOpen = NO;
    ApolloFeedContentMode mode = ApolloFeedModeOnOpen(NSUserDefaults.standardUserDefaults, NSDate.date);
    if (mode == contentMode) return;
    contentMode = mode;
    [NSNotificationCenter.defaultCenter postNotificationName:modeChanged object:nil];
}

ApolloFeedFilter *ApolloCurrentFeedFilter(id node) {
    return objc_getAssociatedObject(node, &filterKey);
}

@interface ApolloFeedMenu : NSObject <UIGestureRecognizerDelegate>
@property(nonatomic, weak) UIViewController *feed;
@property(nonatomic, strong) UIButton *button;
@property(nonatomic, strong) UIStackView *panel;
@property(nonatomic, strong) UITapGestureRecognizer *outside;
@property(nonatomic, strong) UIScrollView *observedScroll;
@property(nonatomic, strong) ApolloFeedFilter *filter;
@property(nonatomic, copy) NSArray *identity;
@property(nonatomic) CGPoint position;
@end

@implementation ApolloFeedMenu

- (instancetype)initWithFeed:(UIViewController *)feed {
    if ((self = [super init])) {
        _feed = feed;
        NSArray *saved = [NSUserDefaults.standardUserDefaults arrayForKey:positionKey];
        _position = saved.count == 2 ? CGPointMake([saved[0] doubleValue], [saved[1] doubleValue]) : CGPointMake(1, 1);
        _button = [UIButton buttonWithType:UIButtonTypeCustom];
        _button.layer.cornerRadius = 22;
        _button.layer.cornerCurve = kCACornerCurveContinuous;
        _button.backgroundColor = UIColor.secondarySystemBackgroundColor;
        _button.layer.shadowColor = UIColor.blackColor.CGColor;
        _button.layer.shadowOffset = CGSizeMake(0, 2);
        _button.layer.shadowOpacity = 0.18;
        _button.layer.shadowRadius = 5;
        [_button setImage:[UIImage systemImageNamed:@"eye.slash"] forState:UIControlStateNormal];
        [_button addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
        [_button addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
        _button.accessibilityLabel = @"Feed filters";
        _button.accessibilityHint = @"Opens filter options. Drag to move.";
        [feed.view addSubview:_button];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(modeChanged:)
                                                  name:modeChanged object:nil];
        [self layout];
    }
    return self;
}

- (CGRect)usableArea {
    UIView *view = self.feed.view;
    CGRect area = view.safeAreaLayoutGuide.layoutFrame;
    UITabBar *bar = self.feed.tabBarController.tabBar;
    if (bar.window && !bar.hidden && bar.alpha > 0.01) {
        CGRect overlap = CGRectIntersection(area, [bar convertRect:bar.bounds toView:view]);
        if (!CGRectIsNull(overlap)) {
            if (CGRectGetWidth(overlap) > area.size.width / 2 && CGRectGetMaxY(overlap) >= CGRectGetMaxY(area)-1)
                area.size.height = CGRectGetMinY(overlap) - area.origin.y;
            else if (CGRectGetHeight(overlap) > area.size.height / 2 && CGRectGetMaxX(overlap) >= CGRectGetMaxX(area)-1)
                area.size.width = CGRectGetMinX(overlap) - area.origin.x;
        }
    }
    return CGRectInset(area, 10, 10);
}

- (void)layout {
    CGRect area = [self usableArea];
    if (CGRectIsEmpty(area)) return;
    CGFloat x = area.origin.x + self.position.x * MAX(0, area.size.width - 44);
    CGFloat y = area.origin.y + self.position.y * MAX(0, area.size.height - 44);
    self.button.frame = CGRectMake(round(x), round(y), 44, 44);
    UIView *host = self.feed.view;
    if (!self.button.hidden && !self.panel && host.subviews.lastObject != self.button) [host bringSubviewToFront:self.button];
    if (!self.panel) return;
    CGFloat panelWidth = MIN(206, area.size.width);
    CGFloat height = MIN(4 * 44 + 3 * 4, area.size.height);
    CGRect panel = CGRectMake(CGRectGetMaxX(area) - panelWidth, CGRectGetMaxY(area) - height, panelWidth, height);
    if (CGRectIntersectsRect(CGRectInset(panel, -4, -4), self.button.frame)) {
        panel.origin.y = MAX(area.origin.y, CGRectGetMinY(self.button.frame) - 6 - height);
        if (CGRectIntersectsRect(panel, self.button.frame))
            panel.origin.x = MAX(area.origin.x, CGRectGetMinX(self.button.frame) - 6 - panelWidth);
    }
    self.panel.bounds = (CGRect){CGPointZero, panel.size};
    self.panel.center = CGPointMake(CGRectGetMidX(panel), CGRectGetMidY(panel));
    if (host.subviews.lastObject != self.panel) [host bringSubviewToFront:self.panel];
}

- (void)drag:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) [self dismiss];
    CGRect area = [self usableArea];
    CGPoint delta = [pan translationInView:self.feed.view];
    [pan setTranslation:CGPointZero inView:self.feed.view];
    CGFloat dx = MAX(1, area.size.width - self.button.bounds.size.width);
    CGFloat dy = MAX(1, area.size.height - self.button.bounds.size.height);
    self.position = CGPointMake(MIN(1, MAX(0, self.position.x + delta.x / dx)),
                                MIN(1, MAX(0, self.position.y + delta.y / dy)));
    [self layout];
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled)
        [NSUserDefaults.standardUserDefaults setObject:@[@(self.position.x), @(self.position.y)] forKey:positionKey];
}

- (NSArray *)feedIdentity {
    NSInteger tag = ApolloPostsTypeTagFromViewController(self.feed);
    NSString *name = ApolloNamedSubredditForPostsController(self.feed) ?: self.feed.navigationItem.title ?: self.feed.title ?: @"";
    BOOL forYou = tag == 6 && [NSUserDefaults.standardUserDefaults boolForKey:UDKeyHomeFeedForYou];
    return @[@(tag), name.lowercaseString, @(forYou)];
}

- (void)applyFilter:(ApolloFeedFilter *)filter {
    self.filter = (filter.seenIDs.count || filter.mode != ApolloFeedAllContent) ? filter : nil;
    self.identity = self.filter.seenIDs.count ? [self feedIdentity] : nil;
    id table = ApolloObjectIvar(self.feed, "tableNode");
    objc_setAssociatedObject(table, &filterKey, self.filter, OBJC_ASSOCIATION_RETAIN);
    if ([table respondsToSelector:@selector(reloadData)]) [table reloadData];
}

- (void)useCurrentMode {
    if (self.filter.mode != contentMode)
        [self applyFilter:[(self.filter ?: [ApolloFeedFilter new]) withMode:contentMode]];
}

- (void)modeChanged:(NSNotification *)notification {
    [self dismiss];
    [self useCurrentMode];
}

- (void)checkFeed {
    if (self.identity && ![self.identity isEqual:[self feedIdentity]]) {
        [self dismiss];
        if (self.filter.seenIDs.count) [self applyFilter:[self.filter unhidingSeen]];
        self.identity = nil;
    }
}

- (void)choose:(UIButton *)sender {
    [self checkFeed];
    if (!self.panel) return;
    ApolloFeedFilter *current = self.filter ?: [ApolloFeedFilter new];
    switch (sender.tag) {
        case 0: {
            NSArray *seen = ApolloReadPostIDsSnapshot() ?: [NSUserDefaults.standardUserDefaults stringArrayForKey:@"ReadPostIDs"];
            [self applyFilter:[current hidingSeenIDs:seen ?: @[]]];
            break;
        }
        case 1: [self applyFilter:[current unhidingSeen]]; break;
        case 2:
        case 3: {
            ApolloFeedContentMode choice = sender.tag == 2 ? ApolloFeedHideNSFW : ApolloFeedOnlyNSFW;
            contentMode = [current togglingMode:choice].mode;
            ApolloFeedRememberMode(NSUserDefaults.standardUserDefaults, contentMode);
            [NSNotificationCenter.defaultCenter postNotificationName:modeChanged object:nil];
            break;
        }
    }
    [self dismiss];
}

- (UIButton *)row:(NSInteger)index title:(NSString *)title icon:(NSString *)symbol selected:(BOOL)selected {
    UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
    row.tag = index;
    row.layer.cornerRadius = 13;
    row.layer.cornerCurve = kCACornerCurveContinuous;
    row.clipsToBounds = YES;
    UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial]];
    glass.userInteractionEnabled = NO;
    glass.frame = row.bounds;
    glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [row insertSubview:glass atIndex:0];
    UILabel *label = [UILabel new];
    label.text = title;
    label.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.tintColor = selected ? self.button.tintColor : UIColor.secondaryLabelColor;
    UIImageView *check = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"]];
    check.contentMode = UIViewContentModeScaleAspectFit;
    check.hidden = !selected;
    UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label, check]];
    line.userInteractionEnabled = NO;
    line.alignment = UIStackViewAlignmentCenter;
    line.spacing = 8;
    line.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:line];
    [NSLayoutConstraint activateConstraints:@[
        [line.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:12],
        [line.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-12],
        [line.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [icon.widthAnchor constraintEqualToConstant:20], [check.widthAnchor constraintEqualToConstant:15]
    ]];
    row.accessibilityLabel = title;
    if (selected) row.accessibilityTraits |= UIAccessibilityTraitSelected;
    [row addTarget:self action:@selector(choose:) forControlEvents:UIControlEventTouchUpInside];
    return row;
}

- (void)toggleMenu {
    if (self.panel) { [self dismiss]; return; }
    [self checkFeed];
    self.identity = [self feedIdentity];
    self.panel = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self row:0 title:@"Hide seen posts" icon:@"eye.slash" selected:self.filter.seenIDs.count > 0],
        [self row:1 title:@"Unhide seen posts" icon:@"arrow.uturn.backward" selected:NO],
        [self row:2 title:@"Hide NSFW posts" icon:@"hand.raised" selected:self.filter.mode == ApolloFeedHideNSFW],
        [self row:3 title:@"Only NSFW posts" icon:@"eye" selected:self.filter.mode == ApolloFeedOnlyNSFW]
    ]];
    self.panel.axis = UILayoutConstraintAxisVertical;
    self.panel.spacing = 4;
    self.panel.distribution = UIStackViewDistributionFillEqually;
    [self.feed.view addSubview:self.panel];
    [self layout];
    self.outside = [[UITapGestureRecognizer alloc] initWithTarget:nil action:NULL];
    self.outside.delegate = self;
    self.outside.cancelsTouchesInView = NO;
    [self.button.window addGestureRecognizer:self.outside];
    UIView *tableView = ApolloNodeView(ApolloObjectIvar(self.feed, "tableNode"));
    if ([tableView isKindOfClass:UIScrollView.class]) {
        self.observedScroll = (UIScrollView *)tableView;
        [self.observedScroll addObserver:self forKeyPath:@"contentOffset"
                                 options:NSKeyValueObservingOptionOld | NSKeyValueObservingOptionNew context:&scrollObservation];
        [self.observedScroll.panGestureRecognizer addTarget:self action:@selector(feedPanned:)];
    }
    UIStackView *panel = self.panel;
    panel.alpha = 0;
    if (!UIAccessibilityIsReduceMotionEnabled()) panel.transform = CGAffineTransformMake(0.96, 0, 0, 0.96, 4, 8);
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        panel.transform = CGAffineTransformIdentity;
        panel.alpha = 1;
    } completion:nil];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    if (![touch.view isDescendantOfView:self.panel] && ![touch.view isDescendantOfView:self.button]) [self dismiss];
    return NO; // The original tap still reaches its feed row or navigation control.
}

- (void)feedPanned:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) [self dismiss];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context == &scrollObservation) {
        if (![change[NSKeyValueChangeOldKey] isEqual:change[NSKeyValueChangeNewKey]]) [self dismiss];
        return;
    }
    [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

- (void)dismiss {
    [self.observedScroll removeObserver:self forKeyPath:@"contentOffset" context:&scrollObservation];
    [self.observedScroll.panGestureRecognizer removeTarget:self action:@selector(feedPanned:)];
    self.observedScroll = nil;
    [self.outside.view removeGestureRecognizer:self.outside];
    self.outside = nil;
    [self.panel removeFromSuperview];
    self.panel = nil;
    if (!self.filter.seenIDs.count) self.identity = nil;
}

- (void)dealloc {
    [self dismiss];
    [_button removeFromSuperview];
}
@end

static void SyncMenu(UIViewController *feed) {
    if (!NSThread.isMainThread || ApolloIsRecentlyReadFeed(feed)) return;
    if (needsForegroundOpen && UIApplication.sharedApplication.applicationState != UIApplicationStateBackground)
        OpenFilterSession();
    ApolloFeedMenu *menu = objc_getAssociatedObject(feed, &menuKey);
    UIButton *native = ApolloObjectIvar(feed, "hideReadPostsButton");
    BOOL enabled = [NSUserDefaults.standardUserDefaults boolForKey:@"ShowHideReadPostsFloatingActionButton"];
    BOOL showButton = enabled && [native isKindOfClass:UIButton.class] && native.superview;
    if (showButton && !objc_getAssociatedObject(native, &replacedButtonKey)) {
        objc_setAssociatedObject(native, &replacedButtonKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        native.hidden = YES;
    } else if (!showButton && objc_getAssociatedObject(native, &replacedButtonKey)) {
        objc_setAssociatedObject(native, &replacedButtonKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!menu) {
        menu = [[ApolloFeedMenu alloc] initWithFeed:feed];
        objc_setAssociatedObject(feed, &menuKey, menu, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!showButton && !menu.button.hidden) {
        [menu dismiss];
        if (menu.filter.seenIDs.count) [menu applyFilter:[menu.filter unhidingSeen]];
    }
    menu.button.hidden = !showButton;
    [menu checkFeed];
    [menu useCurrentMode];
    [menu layout];
}

%hook _TtC6Apollo19PostsViewController
- (void)viewDidLoad {
    %orig;
    SyncMenu((UIViewController *)self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    SyncMenu((UIViewController *)self);
}
- (void)hideReadPostsButtonUpdatedWithNotification:(NSNotification *)notification {
    %orig;
    UIViewController *feed = (UIViewController *)self;
    if (feed.isViewLoaded) SyncMenu(feed);
}
- (void)viewWillDisappear:(BOOL)animated {
    [((ApolloFeedMenu *)objc_getAssociatedObject(self, &menuKey)) dismiss];
    %orig;
}
- (void)redditAccountChangedWithNotification:(NSNotification *)notification {
    ApolloFeedMenu *menu = objc_getAssociatedObject(self, &menuKey);
    [menu dismiss];
    if (menu.filter.seenIDs.count) [menu applyFilter:[menu.filter unhidingSeen]];
    %orig;
}
%end

%hook _TtC6Apollo20FloatingActionButton
- (void)setHidden:(BOOL)hidden {
    %orig(hidden || objc_getAssociatedObject(self, &replacedButtonKey) != nil);
}
%end

%hook _TtC6Apollo11ListAdapter
- (id)tableNode:(id)tableNode nodeBlockForRowAtIndexPath:(NSIndexPath *)path {
    id (^makeNode)(void) = %orig;
    ApolloFeedFilter *snapshot = ApolloCurrentFeedFilter(tableNode);
    if (!snapshot || !makeNode) return makeNode;
    return [^id {
        id node = makeNode();
        if (node) objc_setAssociatedObject(node, &filterKey, snapshot, OBJC_ASSOCIATION_RETAIN);
        return node;
    } copy];
}
%end

%ctor {
    %init;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *note) { needsForegroundOpen = YES; }];
    for (NSString *name in @[UIApplicationWillEnterForegroundNotification, UIApplicationDidBecomeActiveNotification]) {
        [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *note) { OpenFilterSession(); }];
    }
}
