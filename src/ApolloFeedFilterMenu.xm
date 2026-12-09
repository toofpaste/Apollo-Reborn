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
        _button.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        [_button addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];
        [_button addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
        _button.accessibilityLabel = @"Feed filters";
        _button.accessibilityHint = @"Opens filter options. Drag to move.";
        [feed.view addSubview:_button];
        [self updateButton];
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
    CGFloat width = self.filter.mode == ApolloFeedAllContent ? 44 : 106;
    CGFloat x = area.origin.x + self.position.x * MAX(0, area.size.width - width);
    CGFloat y = area.origin.y + self.position.y * MAX(0, area.size.height - 44);
    self.button.frame = CGRectMake(round(x), round(y), width, 44);
    UIView *host = self.feed.view;
    if (!self.panel && host.subviews.lastObject != self.button) [host bringSubviewToFront:self.button];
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

- (void)updateButton {
    ApolloFeedContentMode mode = self.filter.mode;
    NSString *title = mode == ApolloFeedHideNSFW ? @"  18+ hidden" : (mode == ApolloFeedOnlyNSFW ? @"  18+ only" : nil);
    NSString *icon = mode == ApolloFeedOnlyNSFW ? @"eye.fill" : (self.filter.seenIDs.count ? @"eye.slash.fill" : @"eye.slash");
    [self.button setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
    [self.button setTitle:title forState:UIControlStateNormal];
    [self.button setTitleColor:self.feed.view.tintColor forState:UIControlStateNormal];
    self.button.accessibilityValue = title ?: (self.filter.seenIDs.count ? @"Seen posts hidden" : @"All posts");
    [self layout];
}

- (NSArray *)feedIdentity {
    NSInteger tag = ApolloPostsTypeTagFromViewController(self.feed);
    NSString *name = ApolloNamedSubredditForPostsController(self.feed) ?: self.feed.navigationItem.title ?: self.feed.title ?: @"";
    BOOL forYou = tag == 6 && [NSUserDefaults.standardUserDefaults boolForKey:UDKeyHomeFeedForYou];
    return @[@(tag), name.lowercaseString, @(forYou)];
}

- (void)applyFilter:(ApolloFeedFilter *)filter {
    self.filter = (filter.seenIDs.count || filter.mode != ApolloFeedAllContent) ? filter : nil;
    self.identity = self.filter ? [self feedIdentity] : nil;
    id table = ApolloObjectIvar(self.feed, "tableNode");
    objc_setAssociatedObject(table, &filterKey, self.filter, OBJC_ASSOCIATION_RETAIN);
    if ([table respondsToSelector:@selector(reloadData)]) [table reloadData];
    [self updateButton];
}

- (void)checkFeed {
    if (self.identity && ![self.identity isEqual:[self feedIdentity]]) {
        [self dismiss];
        if (self.filter) [self applyFilter:nil];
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
        case 2: [self applyFilter:[current togglingMode:ApolloFeedHideNSFW]]; break;
        case 3: [self applyFilter:[current togglingMode:ApolloFeedOnlyNSFW]]; break;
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
        [self row:0 title:@"Hide seen posts" icon:@"eye.slash" selected:NO],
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
    if (!self.filter) self.identity = nil;
}

- (void)dealloc {
    [self dismiss];
    [_button removeFromSuperview];
}
@end

static void SyncMenu(UIViewController *feed) {
    ApolloFeedMenu *menu = objc_getAssociatedObject(feed, &menuKey);
    UIButton *native = ApolloObjectIvar(feed, "hideReadPostsButton");
    BOOL enabled = [NSUserDefaults.standardUserDefaults boolForKey:@"ShowHideReadPostsFloatingActionButton"];
    if (!enabled || ![native isKindOfClass:UIButton.class] || ApolloIsRecentlyReadFeed(feed)) {
        if (menu) {
            [menu dismiss];
            if (menu.filter) [menu applyFilter:nil];
            objc_setAssociatedObject(feed, &menuKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (native) objc_setAssociatedObject(native, &replacedButtonKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (!menu && !native.superview) return;
    if (!objc_getAssociatedObject(native, &replacedButtonKey)) {
        objc_setAssociatedObject(native, &replacedButtonKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        native.hidden = YES;
    }
    if (!menu) {
        menu = [[ApolloFeedMenu alloc] initWithFeed:feed];
        objc_setAssociatedObject(feed, &menuKey, menu, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [menu checkFeed];
    [menu layout];
}

%hook _TtC6Apollo19PostsViewController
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
    if (menu.filter) [menu applyFilter:nil];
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
