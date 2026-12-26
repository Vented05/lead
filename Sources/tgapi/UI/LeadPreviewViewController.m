#import "LeadMenu.h"
#import "Headers.h"

#pragma mark - Swiftgram Defaults Helpers

static NSString *const kPillEdgeRightKey = @"LeadPreviewPillEdgeRight";
static NSString *const kPillFractionYKey = @"LeadPreviewPillFractionY";

static BOOL SGBool(NSString *key, BOOL fallback) {
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  return [d objectForKey:key] != nil ? [d boolForKey:key] : fallback;
}

static NSInteger SGInt(NSString *key, NSInteger fallback) {
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  return [d objectForKey:key] != nil ? [d integerForKey:key] : fallback;
}

static NSString *SGString(NSString *key, NSString *fallback) {
  NSString *val = [[NSUserDefaults standardUserDefaults] stringForKey:key];
  return val.length > 0 ? val : fallback;
}

static NSString *LeadPreviewFormatStars(long long amount) {
  NSNumberFormatter *f = [NSNumberFormatter new];
  f.numberStyle = NSNumberFormatterDecimalStyle;
  return [f stringFromNumber:@(MAX(0, amount))] ?: [NSString stringWithFormat:@"%lld", MAX(0, amount)];
}

static UIColor *LeadTelegramBlue(void) {
  return [UIColor colorWithRed:0.141 green:0.631 blue:0.871 alpha:1.0]; // #24A1DE
}

static UIColor *LeadSaturatedAccent(NSInteger saturationPercent) {
  CGFloat s = MAX(0, MIN(100, saturationPercent)) / 100.0;
  return [UIColor colorWithHue:0.555 saturation:0.83 * s brightness:0.87 alpha:1.0];
}

#pragma mark - Floating Preview Pill Window

@interface LeadPreviewPillWindow : UIWindow
@end

@implementation LeadPreviewPillWindow

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
  UIView *hit = [super hitTest:point withEvent:event];
  return (hit == self || hit == self.rootViewController.view) ? nil : hit;
}

- (BOOL)canBecomeKeyWindow {
  return NO;
}

@end

@interface LeadPreviewPillRootController : UIViewController
@property (nonatomic, weak) UIWindow *host;
@end

@implementation LeadPreviewPillRootController

- (UIViewController *)statusBarSource {
  UIViewController *vc = self.host.rootViewController;
  while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
    vc = vc.presentedViewController;
  }
  while (vc.childViewControllerForStatusBarStyle) {
    vc = vc.childViewControllerForStatusBarStyle;
  }
  return vc;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
  return self.statusBarSource ? self.statusBarSource.preferredStatusBarStyle : UIStatusBarStyleDefault;
}

- (BOOL)prefersStatusBarHidden {
  return self.statusBarSource.prefersStatusBarHidden;
}

- (BOOL)prefersHomeIndicatorAutoHidden {
  return self.statusBarSource.prefersHomeIndicatorAutoHidden;
}

- (UIRectEdge)preferredScreenEdgesDeferringSystemGestures {
  return self.statusBarSource.preferredScreenEdgesDeferringSystemGestures;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
  UIViewController *root = self.host.rootViewController;
  return root ? root.supportedInterfaceOrientations : UIInterfaceOrientationMaskAll;
}

- (BOOL)shouldAutorotate {
  UIViewController *root = self.host.rootViewController;
  return root ? root.shouldAutorotate : YES;
}

@end

static LeadPreviewPillWindow *sPillWindow = nil;
static UIView *sPillView = nil;
static BOOL sPillActive = NO;

@interface LeadPreviewPillHandler : NSObject
+ (instancetype)shared;
- (void)openPreviewTapped;
- (void)dismissTapped;
- (void)handlePan:(UIPanGestureRecognizer *)pan;
@end

static void LeadPositionPill(UIWindow *window, UIView *pill, BOOL animated) {
  if (!window || !pill) return;
  UIEdgeInsets safe = window.safeAreaInsets;
  CGRect bounds = window.bounds;
  CGFloat w = pill.bounds.size.width > 0 ? pill.bounds.size.width : 122;
  CGFloat h = pill.bounds.size.height > 0 ? pill.bounds.size.height : 40;
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  BOOL rightEdge = [d objectForKey:kPillEdgeRightKey] ? [d boolForKey:kPillEdgeRightKey] : YES;
  CGFloat fracY = [d objectForKey:kPillFractionYKey] ? [d doubleForKey:kPillFractionYKey] : 0.78;
  CGFloat minY = safe.top + 60 + h * 0.5;
  CGFloat maxY = MAX(minY, bounds.size.height - safe.bottom - 24 - h * 0.5);
  CGFloat cy = minY + (maxY - minY) * MAX(0.0, MIN(1.0, fracY));
  CGFloat cx = rightEdge ? (bounds.size.width - safe.right - 12 - w * 0.5)
                         : (safe.left + 12 + w * 0.5);
  void (^apply)(void) = ^{
    pill.center = CGPointMake(cx, cy);
  };
  if (animated) {
    LeadSpring(0.45, 0.72, apply, nil);
  } else {
    apply();
  }
}

@implementation LeadPreviewPillHandler

+ (instancetype)shared {
  static LeadPreviewPillHandler *instance;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ instance = [LeadPreviewPillHandler new]; });
  return instance;
}

- (void)openPreviewTapped {
  LeadSelectionHaptic();
  [LeadSwiftgramPreviewPill setTemporarilyHidden:YES];
  [Lead presentPreview];
}

- (void)dismissTapped {
  LeadSelectionHaptic();
  [LeadSwiftgramPreviewPill hide];
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
  UIView *pill = pan.view;
  UIWindow *window = sPillWindow;
  if (!pill || !window) return;
  UIEdgeInsets safe = window.safeAreaInsets;
  CGRect bounds = window.bounds;
  CGFloat w = pill.bounds.size.width;
  CGFloat h = pill.bounds.size.height;
  CGFloat minY = safe.top + 60 + h * 0.5;
  CGFloat maxY = MAX(minY, bounds.size.height - safe.bottom - 24 - h * 0.5);

  if (pan.state == UIGestureRecognizerStateChanged) {
    CGPoint t = [pan translationInView:window];
    [pan setTranslation:CGPointZero inView:window];
    CGFloat nx = MAX(safe.left + 12 + w * 0.5, MIN(bounds.size.width - safe.right - 12 - w * 0.5, pill.center.x + t.x));
    CGFloat ny = MAX(minY, MIN(maxY, pill.center.y + t.y));
    pill.center = CGPointMake(nx, ny);
  } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
    BOOL rightEdge = pill.center.x >= bounds.size.width * 0.5;
    CGFloat fracY = maxY > minY ? (pill.center.y - minY) / (maxY - minY) : 0.78;
    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setBool:rightEdge forKey:kPillEdgeRightKey];
    [d setDouble:fracY forKey:kPillFractionYKey];
    LeadPositionPill(window, pill, YES);
  }
}

@end

@implementation LeadSwiftgramPreviewPill

+ (void)ensureWindow {
  UIWindow *host = LeadMainWindow();
  if (!host.windowScene) return;
  if (sPillWindow && sPillWindow.windowScene == host.windowScene && sPillView) {
    ((LeadPreviewPillRootController *)sPillWindow.rootViewController).host = host;
    return;
  }
  if (sPillWindow) {
    sPillWindow.hidden = YES;
    sPillWindow = nil;
    sPillView = nil;
  }

  LeadPreviewPillWindow *window = [[LeadPreviewPillWindow alloc] initWithWindowScene:host.windowScene];
  window.windowLevel = UIWindowLevelAlert;
  window.backgroundColor = UIColor.clearColor;
  LeadPreviewPillRootController *root = [LeadPreviewPillRootController new];
  root.host = host;
  root.view.backgroundColor = UIColor.clearColor;
  window.rootViewController = root;

  UIVisualEffectView *pill = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial]];
  pill.layer.cornerRadius = 20;
  pill.layer.cornerCurve = kCACornerCurveContinuous;
  pill.layer.borderWidth = 0.5;
  pill.layer.borderColor = [UIColor colorWithWhite:0.5 alpha:0.35].CGColor;
  pill.layer.shadowColor = UIColor.blackColor.CGColor;
  pill.layer.shadowOpacity = 0.22;
  pill.layer.shadowRadius = 10;
  pill.layer.shadowOffset = CGSizeMake(0, 4);
  pill.clipsToBounds = NO;
  pill.frame = CGRectMake(0, 0, 126, 40);

  // Inner clipping container for the blur effect + shadow combo.
  pill.contentView.layer.cornerRadius = 20;
  pill.contentView.layer.cornerCurve = kCACornerCurveContinuous;
  pill.contentView.clipsToBounds = YES;

  LeadPreviewPillHandler *handler = [LeadPreviewPillHandler shared];

  UIButton *openBtn = [UIButton buttonWithType:UIButtonTypeCustom];
  UIImage *eyeIcon = [UIImage systemImageNamed:@"eye"
                             withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]];
  [openBtn setImage:eyeIcon forState:UIControlStateNormal];
  [openBtn setTitle:[@" " stringByAppendingString:LeadL(@"UI_PREVIEW_PILL")] forState:UIControlStateNormal];
  [openBtn setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
  openBtn.tintColor = LeadTelegramBlue();
  openBtn.titleLabel.font = LeadFont(13, UIFontWeightSemibold);
  openBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 6);
  openBtn.translatesAutoresizingMaskIntoConstraints = NO;
  [openBtn addTarget:handler action:@selector(openPreviewTapped) forControlEvents:UIControlEventTouchUpInside];

  UIView *divider = [UIView new];
  divider.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.25];
  divider.translatesAutoresizingMaskIntoConstraints = NO;

  UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
  UIImage *xIcon = [UIImage systemImageNamed:@"xmark"
                           withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightBold]];
  [closeBtn setImage:xIcon forState:UIControlStateNormal];
  closeBtn.tintColor = UIColor.secondaryLabelColor;
  closeBtn.translatesAutoresizingMaskIntoConstraints = NO;
  [closeBtn addTarget:handler action:@selector(dismissTapped) forControlEvents:UIControlEventTouchUpInside];

  [pill.contentView addSubview:openBtn];
  [pill.contentView addSubview:divider];
  [pill.contentView addSubview:closeBtn];

  [NSLayoutConstraint activateConstraints:@[
    [openBtn.leadingAnchor constraintEqualToAnchor:pill.contentView.leadingAnchor],
    [openBtn.topAnchor constraintEqualToAnchor:pill.contentView.topAnchor],
    [openBtn.bottomAnchor constraintEqualToAnchor:pill.contentView.bottomAnchor],
    [openBtn.trailingAnchor constraintEqualToAnchor:divider.leadingAnchor],

    [divider.widthAnchor constraintEqualToConstant:0.5],
    [divider.topAnchor constraintEqualToAnchor:pill.contentView.topAnchor constant:10],
    [divider.bottomAnchor constraintEqualToAnchor:pill.contentView.bottomAnchor constant:-10],
    [divider.trailingAnchor constraintEqualToAnchor:closeBtn.leadingAnchor],

    [closeBtn.widthAnchor constraintEqualToConstant:32],
    [closeBtn.topAnchor constraintEqualToAnchor:pill.contentView.topAnchor],
    [closeBtn.bottomAnchor constraintEqualToAnchor:pill.contentView.bottomAnchor],
    [closeBtn.trailingAnchor constraintEqualToAnchor:pill.contentView.trailingAnchor],
  ]];

  UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:handler action:@selector(handlePan:)];
  [pill addGestureRecognizer:pan];

  [root.view addSubview:pill];
  sPillWindow = window;
  sPillView = pill;
  [window layoutIfNeeded];
  LeadPositionPill(window, pill, NO);
}

+ (void)show {
  dispatch_async(dispatch_get_main_queue(), ^{
    sPillActive = YES;
    [self ensureWindow];
    if (!sPillWindow || !sPillView) return;
    LeadPositionPill(sPillWindow, sPillView, NO);
    sPillWindow.hidden = NO;
    sPillView.alpha = 0;
    sPillView.transform = CGAffineTransformMakeScale(0.86, 0.86);
    LeadSpring(0.4, 0.72, ^{
      sPillView.alpha = 1;
      sPillView.transform = CGAffineTransformIdentity;
    }, nil);
  });
}

+ (void)setTemporarilyHidden:(BOOL)hidden {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (!sPillWindow) return;
    if (!sPillActive) {
      sPillWindow.hidden = YES;
      return;
    }
    if (hidden) {
      sPillWindow.hidden = YES;
    } else {
      LeadPositionPill(sPillWindow, sPillView, NO);
      sPillWindow.hidden = NO;
      sPillView.alpha = 1;
      sPillView.transform = CGAffineTransformIdentity;
    }
  });
}

+ (void)hide {
  dispatch_async(dispatch_get_main_queue(), ^{
    sPillActive = NO;
    if (!sPillWindow) return;
    UIWindow *win = sPillWindow;
    UIView *pill = sPillView;
    [UIView animateWithDuration:0.18 animations:^{
      pill.alpha = 0;
      pill.transform = CGAffineTransformMakeScale(0.85, 0.85);
    } completion:^(__unused BOOL finished) {
      if (!sPillActive) win.hidden = YES;
    }];
  });
}

@end

#pragma mark - Live Preview Controller

typedef NS_ENUM(NSInteger, LeadPreviewTab) {
  LeadPreviewTabChatList = 0,
  LeadPreviewTabMessages = 1,
  LeadPreviewTabProfile = 2,
};

typedef NS_ENUM(NSInteger, LeadPreviewSection) {
  LeadPreviewSectionJump = 0,
  LeadPreviewSectionLeadToggles,
  LeadPreviewSectionSwiftgramStatus,
};

static NSString *const kPreviewCellId = @"LeadCell";

@interface LeadPreviewViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UISegmentedControl *segmented;
@property (nonatomic, strong) UIView *previewHost;
@property (nonatomic, strong) UIView *previewCanvas;
@property (nonatomic, strong) UILabel *captionLabel;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, assign) LeadPreviewTab currentTab;
@property (nonatomic, strong) NSArray<LeadRow *> *leadRows;
@property (nonatomic, strong) NSArray<NSDictionary *> *sgStatusRows;
@end

@implementation LeadPreviewViewController

- (void)viewDidLoad {
  [super viewDidLoad];
  self.title = LeadL(@"UI_PREVIEW_TITLE");
  self.view.backgroundColor = UIColor.systemGroupedBackgroundColor;
  self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

  [self buildLeadRows];
  [self setupTopPreview];
  [self setupTable];
  [self reloadAllAnimated:NO];

  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  [nc addObserver:self selector:@selector(externalChanged:) name:LeadSettingsDidChangeNotification object:nil];
  [nc addObserver:self selector:@selector(externalChanged:) name:NSUserDefaultsDidChangeNotification object:nil];
  [nc addObserver:self selector:@selector(externalChanged:) name:UIApplicationDidBecomeActiveNotification object:nil];
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
  [super viewWillAppear:animated];
  [LeadSwiftgramPreviewPill setTemporarilyHidden:YES];
  [self reloadAllAnimated:NO];
}

- (void)externalChanged:(NSNotification *)note {
  dispatch_async(dispatch_get_main_queue(), ^{
    if (!self.isViewLoaded || !self.view.window) return;
    [self renderPreviewCanvas];
    [self syncVisibleSwitchRows];
    // Refresh only Swiftgram's read-only status section so UISwitch animations stay smooth.
    if ([note.name isEqualToString:NSUserDefaultsDidChangeNotification] && LeadIsSwiftgramClient()) {
      [self rebuildSwiftgramStatusRows];
      if ([self.tableView numberOfSections] > LeadPreviewSectionSwiftgramStatus) {
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:LeadPreviewSectionSwiftgramStatus]
                      withRowAnimation:UITableViewRowAnimationNone];
      }
    }
  });
}

- (void)syncVisibleSwitchRows {
  for (NSIndexPath *path in self.tableView.indexPathsForVisibleRows) {
    if ([self sectionKindFor:path.section] != LeadPreviewSectionLeadToggles) continue;
    LeadCell *cell = [self.tableView cellForRowAtIndexPath:path];
    LeadRow *row = self.leadRows[path.row];
    if (![cell isKindOfClass:[LeadCell class]]) continue;
    if (cell.toggle.on != row.isOn) {
      [cell.toggle setOn:row.isOn animated:YES];
      [cell.tile setActive:row.isOn animated:YES];
    }
  }
}

- (void)buildLeadRows {
  BOOL isSG = LeadIsSwiftgramClient();
  NSMutableArray<LeadRow *> *rows = [NSMutableArray arrayWithObjects:
    [LeadRow toggle:kAntiRevoke title:@"ANTI_REVOKE_TITLE" subtitle:nil symbol:@"trash.slash"],
    [LeadRow toggle:kAntiEdit title:@"ANTI_EDIT_TITLE" subtitle:nil symbol:@"pencil.slash"],
    [LeadRow toggle:kHideTTLLabel title:@"UI_HIDE_TTL_TITLE" subtitle:nil symbol:@"tag.slash"],
    [LeadRow toggle:kVisualStarsEnabled title:@"UI_STARS_TITLE" subtitle:nil symbol:@"star"],
    nil];
  if (!isSG) {
    [rows addObject:[LeadRow toggle:kHideStories title:@"UI_HIDE_STORIES_TITLE" subtitle:nil symbol:@"circle.dashed"]];
    [rows addObject:[LeadRow toggle:kShowPeerInfo title:@"UI_PEER_INFO_TITLE" subtitle:nil symbol:@"number.circle"]];
  }
  self.leadRows = rows;
}

- (void)setupTopPreview {
  UIView *host = [UIView new];
  host.backgroundColor = UIColor.systemGroupedBackgroundColor;
  host.translatesAutoresizingMaskIntoConstraints = NO;
  [self.view addSubview:host];
  self.previewHost = host;

  UISegmentedControl *seg = [[UISegmentedControl alloc] initWithItems:@[
    LeadL(@"UI_PREVIEW_TAB_CHATLIST"),
    LeadL(@"UI_PREVIEW_TAB_MESSAGES"),
    LeadL(@"UI_PREVIEW_TAB_PROFILE"),
  ]];
  seg.selectedSegmentIndex = 1; // Start on Messages (resembles Telegram Appearance preview)
  self.currentTab = LeadPreviewTabMessages;
  [seg addTarget:self action:@selector(tabChanged:) forControlEvents:UIControlEventValueChanged];
  seg.translatesAutoresizingMaskIntoConstraints = NO;
  [host addSubview:seg];
  self.segmented = seg;

  UIView *canvas = [UIView new];
  canvas.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;
  canvas.layer.cornerRadius = 18;
  canvas.layer.cornerCurve = kCACornerCurveContinuous;
  canvas.layer.borderWidth = 0.5;
  canvas.layer.borderColor = [UIColor colorWithWhite:0.5 alpha:0.25].CGColor;
  canvas.clipsToBounds = YES;
  canvas.translatesAutoresizingMaskIntoConstraints = NO;
  [host addSubview:canvas];
  self.previewCanvas = canvas;

  UILabel *caption = [UILabel new];
  caption.font = LeadFont(11.5, UIFontWeightMedium);
  caption.textColor = UIColor.secondaryLabelColor;
  caption.textAlignment = NSTextAlignmentCenter;
  caption.numberOfLines = 1;
  caption.translatesAutoresizingMaskIntoConstraints = NO;
  [host addSubview:caption];
  self.captionLabel = caption;

  [NSLayoutConstraint activateConstraints:@[
    [host.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
    [host.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
    [host.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],

    [seg.topAnchor constraintEqualToAnchor:host.topAnchor constant:8],
    [seg.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:16],
    [seg.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-16],

    [canvas.topAnchor constraintEqualToAnchor:seg.bottomAnchor constant:10],
    [canvas.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:16],
    [canvas.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-16],
    [canvas.heightAnchor constraintEqualToConstant:232],

    [caption.topAnchor constraintEqualToAnchor:canvas.bottomAnchor constant:6],
    [caption.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:16],
    [caption.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-16],
    [caption.bottomAnchor constraintEqualToAnchor:host.bottomAnchor constant:-6],
  ]];
}

- (void)setupTable {
  UITableView *tv = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
  tv.dataSource = self;
  tv.delegate = self;
  tv.backgroundColor = UIColor.systemGroupedBackgroundColor;
  tv.rowHeight = UITableViewAutomaticDimension;
  tv.estimatedRowHeight = 56;
  [tv registerClass:[LeadCell class] forCellReuseIdentifier:kPreviewCellId];
  tv.translatesAutoresizingMaskIntoConstraints = NO;
  [self.view addSubview:tv];
  self.tableView = tv;

  [NSLayoutConstraint activateConstraints:@[
    [tv.topAnchor constraintEqualToAnchor:self.previewHost.bottomAnchor],
    [tv.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
    [tv.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    [tv.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
  ]];
}

- (void)tabChanged:(UISegmentedControl *)seg {
  LeadSelectionHaptic();
  self.currentTab = (LeadPreviewTab)seg.selectedSegmentIndex;
  [self reloadAllAnimated:YES];
}

- (void)reloadAllAnimated:(BOOL)animated {
  [self rebuildSwiftgramStatusRows];
  void (^draw)(void) = ^{
    [self renderPreviewCanvas];
  };
  if (animated) {
    [UIView transitionWithView:self.previewCanvas duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve animations:draw completion:nil];
  } else {
    draw();
  }
  [self.tableView reloadData];
}

#pragma mark - Status Data

static NSDictionary *LeadSGStatus(NSString *title, NSString *value, BOOL active, BOOL restart) {
  return @{ @"title" : title, @"value" : value, @"active" : @(active), @"restart" : @(restart) };
}

- (void)rebuildSwiftgramStatusRows {
  if (!LeadIsSwiftgramClient()) {
    self.sgStatusRows = @[];
    return;
  }
  NSMutableArray *rows = [NSMutableArray array];
  if (self.currentTab == LeadPreviewTabChatList) {
    BOOL compactList = SGBool(@"compactChatList", NO);
    NSString *lines = SGString(@"chatListLines", @"3");
    BOOL hideStories = SGBool(@"hideStories", NO);
    BOOL allChatsHidden = SGBool(@"allChatsHidden", NO);
    NSString *allTitle = SGString(@"allChatsTitleLengthOverride", @"none");
    BOOL compactFolders = SGBool(@"compactFolderNames", NO);
    BOOL hideTabBar = SGBool(@"hideTabBar", NO);
    BOOL showTabNames = SGBool(@"showTabNames", YES);
    BOOL hideNews = SGBool(@"hideNewsTab", NO);
    BOOL searchBtn = SGBool(@"tabBarSearchEnabled", YES);
    BOOL wideTabBar = SGBool(@"wideTabBar", NO);
    NSInteger sat = SGInt(@"accountColorsSaturation", 100);

    [rows addObject:LeadSGStatus(@"Compact Chat List", compactList ? @"On" : @"Off", compactList, YES)];
    [rows addObject:LeadSGStatus(@"Chat List Lines", lines, ![lines isEqualToString:@"3"], YES)];
    [rows addObject:LeadSGStatus(@"Hide Stories", hideStories ? @"On" : @"Off", hideStories, NO)];
    [rows addObject:LeadSGStatus(@"Hide \"All Chats\"", allChatsHidden ? @"On" : @"Off", allChatsHidden, YES)];
    [rows addObject:LeadSGStatus(@"\"All Chats\" Title", allTitle.capitalizedString, ![allTitle isEqualToString:@"none"], NO)];
    [rows addObject:LeadSGStatus(@"Smaller Folder Spacing", compactFolders ? @"On" : @"Off", compactFolders, YES)];
    [rows addObject:LeadSGStatus(@"Hide Tab Bar", hideTabBar ? @"On" : @"Off", hideTabBar, YES)];
    [rows addObject:LeadSGStatus(@"Show Tab Names", showTabNames ? @"On" : @"Off", showTabNames, YES)];
    [rows addObject:LeadSGStatus(@"Hide Feed Tab", hideNews ? @"On" : @"Off", hideNews, NO)];
    [rows addObject:LeadSGStatus(@"Search Button", searchBtn ? @"On" : @"Off", searchBtn, NO)];
    [rows addObject:LeadSGStatus(@"Wide Tab Bar", wideTabBar ? @"On" : @"Off", wideTabBar, YES)];
    [rows addObject:LeadSGStatus(@"Account Color Saturation", [NSString stringWithFormat:@"%ld%%", (long)sat], sat != 100, NO)];
  } else if (self.currentTab == LeadPreviewTabMessages) {
    BOOL widePosts = SGBool(@"wideChannelPosts", NO);
    BOOL seconds = SGBool(@"secondsInMessages", NO);
    BOOL hideReactions = SGBool(@"hideReactions", NO);
    BOOL hideBottomBtn = SGBool(@"hideChannelBottomButton", NO);
    BOOL quickTranslate = SGBool(@"quickTranslateButton", NO);
    BOOL toolbar = SGBool(@"inputToolbar", NO);
    BOOL hideRec = SGBool(@"hideRecordingButton", NO);
    BOOL noSendAs = SGBool(@"disableSendAsButton", NO);
    NSInteger stickerSize = SGInt(@"stickerSize", 100);
    BOOL stickerTS = SGBool(@"stickerTimestamp", YES);

    [rows addObject:LeadSGStatus(@"Wide Posts in Channels", widePosts ? @"On" : @"Off", widePosts, NO)];
    [rows addObject:LeadSGStatus(@"Seconds in Messages", seconds ? @"On" : @"Off", seconds, NO)];
    [rows addObject:LeadSGStatus(@"Hide Reactions", hideReactions ? @"On" : @"Off", hideReactions, NO)];
    [rows addObject:LeadSGStatus(@"Hide Channel Bottom Panel", hideBottomBtn ? @"On" : @"Off", hideBottomBtn, NO)];
    [rows addObject:LeadSGStatus(@"Quick Translate Button", quickTranslate ? @"On" : @"Off", quickTranslate, NO)];
    [rows addObject:LeadSGStatus(@"Formatting Panel", toolbar ? @"On" : @"Off", toolbar, NO)];
    [rows addObject:LeadSGStatus(@"Hide Voice Record Button", hideRec ? @"On" : @"Off", hideRec, NO)];
    [rows addObject:LeadSGStatus(@"Hide \"Send as\" Button", noSendAs ? @"On" : @"Off", noSendAs, NO)];
    [rows addObject:LeadSGStatus(@"Sticker Size", [NSString stringWithFormat:@"%ld%%", (long)stickerSize], stickerSize != 100, NO)];
    [rows addObject:LeadSGStatus(@"Sticker Timestamp", stickerTS ? @"On" : @"Off", stickerTS, NO)];
  } else {
    BOOL showID = SGBool(@"showProfileId", YES);
    BOOL showDC = SGBool(@"showDC", NO);
    BOOL showReg = SGBool(@"showRegDate", YES);
    BOOL showCreated = SGBool(@"showCreationDate", YES);
    BOOL showJoin = SGBool(@"showJoinDate", YES);

    [rows addObject:LeadSGStatus(@"Show Profile ID", showID ? @"On" : @"Off", showID, NO)];
    [rows addObject:LeadSGStatus(@"Show Data Center", showDC ? @"On" : @"Off", showDC, NO)];
    [rows addObject:LeadSGStatus(@"Show Registration Date", showReg ? @"On" : @"Off", showReg, NO)];
    [rows addObject:LeadSGStatus(@"Show Chat Creation Date", showCreated ? @"On" : @"Off", showCreated, NO)];
    [rows addObject:LeadSGStatus(@"Show Chat Join Date", showJoin ? @"On" : @"Off", showJoin, NO)];
  }
  self.sgStatusRows = rows;
}

#pragma mark - Canvas Rendering

- (void)renderPreviewCanvas {
  for (UIView *sub in self.previewCanvas.subviews) [sub removeFromSuperview];

  switch (self.currentTab) {
  case LeadPreviewTabChatList:
    [self renderChatListPreview];
    break;
  case LeadPreviewTabMessages:
    [self renderMessagesPreview];
    break;
  case LeadPreviewTabProfile:
    [self renderProfilePreview];
    break;
  }
}

- (UIView *)chipWithText:(NSString *)text fontSize:(CGFloat)size bg:(UIColor *)bg fg:(UIColor *)fg radius:(CGFloat)radius {
  UIView *wrap = [UIView new];
  wrap.backgroundColor = bg;
  wrap.layer.cornerRadius = radius;
  wrap.layer.cornerCurve = kCACornerCurveContinuous;
  UILabel *l = [UILabel new];
  l.text = text;
  l.font = LeadFont(size, UIFontWeightSemibold);
  l.textColor = fg;
  l.translatesAutoresizingMaskIntoConstraints = NO;
  [wrap addSubview:l];
  [NSLayoutConstraint activateConstraints:@[
    [l.topAnchor constraintEqualToAnchor:wrap.topAnchor constant:2.5],
    [l.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor constant:-2.5],
    [l.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:7],
    [l.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-7],
  ]];
  return wrap;
}

- (void)renderChatListPreview {
  BOOL isSG = LeadIsSwiftgramClient();
  BOOL compactList = isSG && SGBool(@"compactChatList", NO);
  NSInteger lines = isSG ? MAX(1, MIN(3, SGString(@"chatListLines", @"3").integerValue)) : 2;
  BOOL hideStories = isSG ? SGBool(@"hideStories", NO) : [[NSUserDefaults standardUserDefaults] boolForKey:kHideStories];
  BOOL allChatsHidden = isSG && SGBool(@"allChatsHidden", NO);
  NSString *allTitleMode = isSG ? SGString(@"allChatsTitleLengthOverride", @"none") : @"none";
  BOOL compactFolders = isSG && SGBool(@"compactFolderNames", NO);
  BOOL hideTabBar = isSG && SGBool(@"hideTabBar", NO);
  BOOL showTabNames = !isSG || SGBool(@"showTabNames", YES);
  BOOL hideNews = isSG && SGBool(@"hideNewsTab", NO);
  BOOL searchBtn = !isSG || SGBool(@"tabBarSearchEnabled", YES);
  BOOL wideTabBar = isSG && SGBool(@"wideTabBar", NO);
  NSInteger sat = isSG ? SGInt(@"accountColorsSaturation", 100) : 100;
  UIColor *accent = LeadSaturatedAccent(sat);

  UIStackView *root = [UIStackView new];
  root.axis = UILayoutConstraintAxisVertical;
  root.spacing = compactList ? 3 : 5;
  root.translatesAutoresizingMaskIntoConstraints = NO;
  [self.previewCanvas addSubview:root];

  // Stories bar
  if (!hideStories) {
    UIStackView *stories = [UIStackView new];
    stories.spacing = 10;
    stories.alignment = UIStackViewAlignmentCenter;
    NSArray *storyColors = @[ LeadTelegramBlue(), [UIColor systemPurpleColor], [UIColor systemOrangeColor] ];
    NSArray *names = @[ @"My Story", @"Bob", @"Maya" ];
    for (NSUInteger i = 0; i < 3; i++) {
      UIView *ring = [UIView new];
      ring.layer.cornerRadius = 15;
      ring.layer.borderWidth = 1.8;
      ring.layer.borderColor = ((UIColor *)storyColors[i]).CGColor;
      ring.translatesAutoresizingMaskIntoConstraints = NO;
      [ring.widthAnchor constraintEqualToConstant:30].active = YES;
      [ring.heightAnchor constraintEqualToConstant:30].active = YES;

      UIView *dot = [UIView new];
      dot.backgroundColor = [(UIColor *)storyColors[i] colorWithAlphaComponent:0.25];
      dot.layer.cornerRadius = 11.5;
      dot.translatesAutoresizingMaskIntoConstraints = NO;
      [ring addSubview:dot];
      [NSLayoutConstraint activateConstraints:@[
        [dot.centerXAnchor constraintEqualToAnchor:ring.centerXAnchor],
        [dot.centerYAnchor constraintEqualToAnchor:ring.centerYAnchor],
        [dot.widthAnchor constraintEqualToConstant:23],
        [dot.heightAnchor constraintEqualToConstant:23],
      ]];

      UILabel *n = [UILabel new];
      n.text = names[i];
      n.font = LeadFont(9, UIFontWeightMedium);
      n.textColor = UIColor.secondaryLabelColor;
      UIStackView *col = [[UIStackView alloc] initWithArrangedSubviews:@[ ring, n ]];
      col.axis = UILayoutConstraintAxisVertical;
      col.alignment = UIStackViewAlignmentCenter;
      col.spacing = 1.5;
      [stories addArrangedSubview:col];
    }
    [stories addArrangedSubview:[UIView new]];
    [root addArrangedSubview:stories];
  }

  // Folders row
  UIStackView *folders = [UIStackView new];
  folders.spacing = compactFolders ? 6 : 14;
  folders.alignment = UIStackViewAlignmentCenter;
  NSMutableArray<NSString *> *tabs = [NSMutableArray array];
  if (!allChatsHidden) {
    if ([allTitleMode isEqualToString:@"short"]) [tabs addObject:@"All"];
    else if ([allTitleMode isEqualToString:@"long"]) [tabs addObject:@"All Chats"];
    else [tabs addObject:@"All Chats"];
  }
  [tabs addObjectsFromArray:@[ @"Work", @"News" ]];
  for (NSUInteger i = 0; i < tabs.count; i++) {
    UILabel *t = [UILabel new];
    t.text = tabs[i];
    t.font = LeadFont(11, i == 0 ? UIFontWeightBold : UIFontWeightMedium);
    t.textColor = i == 0 ? accent : UIColor.secondaryLabelColor;
    [folders addArrangedSubview:t];
  }
  [folders addArrangedSubview:[UIView new]];
  [root addArrangedSubview:folders];

  // Chat rows
  NSArray *chats = @[
    @{ @"name" : @"Bob Harris", @"msg" : @"Morning! Did you check the updated preview card? It updates live now as you switch settings.", @"time" : @"10:20", @"badge" : @"3", @"c" : [UIColor systemIndigoColor] },
    @{ @"name" : @"Design Team", @"msg" : @"Uploaded the new icons and layout notes for testing on iOS.", @"time" : @"09:48", @"badge" : @"", @"c" : [UIColor systemTealColor] },
    @{ @"name" : @"Alex Rivera", @"msg" : @"Sent a voice message (0:23)", @"time" : @"09:12", @"badge" : @"1", @"c" : [UIColor systemOrangeColor] },
  ];
  UIStackView *list = [UIStackView new];
  list.axis = UILayoutConstraintAxisVertical;
  list.spacing = compactList ? 4 : 7;
  NSInteger maxRows = (hideStories && compactList) ? 3 : (lines >= 3 ? 2 : 3);
  for (NSInteger i = 0; i < maxRows && i < (NSInteger)chats.count; i++) {
    NSDictionary *c = chats[i];
    UIView *av = [UIView new];
    CGFloat avSide = compactList ? 26 : 32;
    av.backgroundColor = [(UIColor *)c[@"c"] colorWithAlphaComponent:0.25];
    av.layer.cornerRadius = avSide * 0.5;
    av.translatesAutoresizingMaskIntoConstraints = NO;
    [av.widthAnchor constraintEqualToConstant:avSide].active = YES;
    [av.heightAnchor constraintEqualToConstant:avSide].active = YES;

    UILabel *init = [UILabel new];
    init.text = [c[@"name"] substringToIndex:1];
    init.font = LeadRoundedFont(compactList ? 12 : 14, UIFontWeightBold);
    init.textColor = c[@"c"];
    init.translatesAutoresizingMaskIntoConstraints = NO;
    [av addSubview:init];
    [init.centerXAnchor constraintEqualToAnchor:av.centerXAnchor].active = YES;
    [init.centerYAnchor constraintEqualToAnchor:av.centerYAnchor].active = YES;

    UILabel *nameL = [UILabel new];
    nameL.text = c[@"name"];
    nameL.font = LeadFont(11.5, UIFontWeightSemibold);
    UILabel *timeL = [UILabel new];
    timeL.text = c[@"time"];
    timeL.font = LeadFont(9.5, UIFontWeightRegular);
    timeL.textColor = UIColor.tertiaryLabelColor;
    [timeL setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *topLine = [[UIStackView alloc] initWithArrangedSubviews:@[ nameL, timeL ]];
    topLine.spacing = 6;

    UILabel *msgL = [UILabel new];
    msgL.text = c[@"msg"];
    msgL.font = LeadFont(10, UIFontWeightRegular);
    msgL.textColor = UIColor.secondaryLabelColor;
    msgL.numberOfLines = lines;
    UIStackView *bottomLine = [[UIStackView alloc] initWithArrangedSubviews:@[ msgL ]];
    bottomLine.alignment = UIStackViewAlignmentTop;
    bottomLine.spacing = 6;
    if ([c[@"badge"] length] > 0) {
      UIView *badge = [self chipWithText:c[@"badge"] fontSize:9 bg:accent fg:UIColor.whiteColor radius:7.5];
      [badge setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
      [bottomLine addArrangedSubview:badge];
    }

    UIStackView *texts = [[UIStackView alloc] initWithArrangedSubviews:@[ topLine, bottomLine ]];
    texts.axis = UILayoutConstraintAxisVertical;
    texts.spacing = 1;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[ av, texts ]];
    row.spacing = 8;
    row.alignment = UIStackViewAlignmentCenter;
    [list addArrangedSubview:row];
  }
  [root addArrangedSubview:list];

  UIView *spacer = [UIView new];
  [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];
  [root addArrangedSubview:spacer];

  // Bottom tab bar
  if (!hideTabBar) {
    UIView *bar = [UIView new];
    bar.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.12];
    bar.layer.cornerRadius = 15;
    bar.layer.cornerCurve = kCACornerCurveContinuous;
    bar.translatesAutoresizingMaskIntoConstraints = NO;
    [bar.heightAnchor constraintEqualToConstant:showTabNames ? 34 : 28].active = YES;

    UIStackView *items = [UIStackView new];
    items.distribution = wideTabBar ? UIStackViewDistributionFillEqually : UIStackViewDistributionEqualSpacing;
    items.alignment = UIStackViewAlignmentCenter;
    items.spacing = 14;
    items.translatesAutoresizingMaskIntoConstraints = NO;
    [bar addSubview:items];

    NSMutableArray *tabDefs = [NSMutableArray arrayWithObjects:
      @[ @"person.2", @"Contacts" ],
      @[ @"bubble.left.and.bubble.right", @"Chats" ],
      nil];
    if (!hideNews) [tabDefs addObject:@[ @"newspaper", @"Feed" ]];
    [tabDefs addObject:@[ @"gear", @"Settings" ]];

    for (NSUInteger i = 0; i < tabDefs.count; i++) {
      NSArray *def = tabDefs[i];
      BOOL active = [def[1] isEqualToString:@"Chats"];
      UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:def[0]
                                                                     withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold]]];
      iv.tintColor = active ? accent : UIColor.secondaryLabelColor;
      UIStackView *col = [UIStackView new];
      col.axis = UILayoutConstraintAxisVertical;
      col.alignment = UIStackViewAlignmentCenter;
      col.spacing = 1;
      [col addArrangedSubview:iv];
      if (showTabNames) {
        UILabel *l = [UILabel new];
        l.text = def[1];
        l.font = LeadFont(8, UIFontWeightMedium);
        l.textColor = active ? accent : UIColor.secondaryLabelColor;
        [col addArrangedSubview:l];
      }
      [items addArrangedSubview:col];
    }

    UIStackView *barRow = [[UIStackView alloc] initWithArrangedSubviews:@[ bar ]];
    barRow.spacing = 8;
    barRow.alignment = UIStackViewAlignmentCenter;
    if (searchBtn) {
      UIView *searchCircle = [UIView new];
      searchCircle.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.12];
      searchCircle.layer.cornerRadius = 15;
      searchCircle.translatesAutoresizingMaskIntoConstraints = NO;
      [searchCircle.widthAnchor constraintEqualToConstant:30].active = YES;
      [searchCircle.heightAnchor constraintEqualToConstant:30].active = YES;
      UIImageView *mg = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"
                                                                     withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold]]];
      mg.tintColor = UIColor.secondaryLabelColor;
      mg.translatesAutoresizingMaskIntoConstraints = NO;
      [searchCircle addSubview:mg];
      [mg.centerXAnchor constraintEqualToAnchor:searchCircle.centerXAnchor].active = YES;
      [mg.centerYAnchor constraintEqualToAnchor:searchCircle.centerYAnchor].active = YES;
      [barRow addArrangedSubview:searchCircle];
    }

    [NSLayoutConstraint activateConstraints:@[
      [items.leadingAnchor constraintEqualToAnchor:bar.leadingAnchor constant:16],
      [items.trailingAnchor constraintEqualToAnchor:bar.trailingAnchor constant:-16],
      [items.centerYAnchor constraintEqualToAnchor:bar.centerYAnchor],
    ]];
    [root addArrangedSubview:barRow];
  }

  [NSLayoutConstraint activateConstraints:@[
    [root.topAnchor constraintEqualToAnchor:self.previewCanvas.topAnchor constant:10],
    [root.bottomAnchor constraintEqualToAnchor:self.previewCanvas.bottomAnchor constant:-10],
    [root.leadingAnchor constraintEqualToAnchor:self.previewCanvas.leadingAnchor constant:12],
    [root.trailingAnchor constraintEqualToAnchor:self.previewCanvas.trailingAnchor constant:-12],
  ]];

  self.captionLabel.text = isSG
      ? [NSString stringWithFormat:@"%ld-line preview · Folders: %@ · Bottom style: iOS", (long)lines, allChatsHidden ? @"All hidden" : @"All shown"]
      : @"Chat List preview (Lead settings)";
}

- (void)renderMessagesPreview {
  BOOL isSG = LeadIsSwiftgramClient();
  BOOL widePosts = isSG && SGBool(@"wideChannelPosts", NO);
  BOOL seconds = isSG && SGBool(@"secondsInMessages", NO);
  BOOL hideReactions = isSG && SGBool(@"hideReactions", NO);
  BOOL hideBottomBtn = isSG && SGBool(@"hideChannelBottomButton", NO);
  BOOL quickTranslate = isSG && SGBool(@"quickTranslateButton", NO);
  BOOL toolbar = isSG && SGBool(@"inputToolbar", NO);
  BOOL hideRec = isSG && SGBool(@"hideRecordingButton", NO);
  BOOL noSendAs = isSG && SGBool(@"disableSendAsButton", NO);
  NSInteger stickerSize = isSG ? MAX(50, MIN(150, SGInt(@"stickerSize", 100))) : 100;
  BOOL stickerTS = !isSG || SGBool(@"stickerTimestamp", YES);

  BOOL antiRevoke = [[NSUserDefaults standardUserDefaults] boolForKey:kAntiRevoke];
  BOOL antiEdit = [[NSUserDefaults standardUserDefaults] boolForKey:kAntiEdit];
  BOOL hideTTL = [[NSUserDefaults standardUserDefaults] boolForKey:kHideTTLLabel];

  self.previewCanvas.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
    return traits.userInterfaceStyle == UIUserInterfaceStyleDark
               ? [UIColor colorWithRed:0.06 green:0.06 blue:0.09 alpha:1.0]
               : [UIColor colorWithRed:0.90 green:0.93 blue:0.96 alpha:1.0];
  }];

  UIStackView *root = [UIStackView new];
  root.axis = UILayoutConstraintAxisVertical;
  root.spacing = 6;
  root.translatesAutoresizingMaskIntoConstraints = NO;
  [self.previewCanvas addSubview:root];

  NSString *timeStr = seconds ? @"10:20:42 AM" : @"10:20 AM";

  // Incoming bubble
  UIView *inBubble = [UIView new];
  inBubble.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
    return traits.userInterfaceStyle == UIUserInterfaceStyleDark
               ? [UIColor colorWithRed:0.15 green:0.15 blue:0.19 alpha:1.0]
               : UIColor.whiteColor;
  }];
  inBubble.layer.cornerRadius = 14;
  inBubble.layer.cornerCurve = kCACornerCurveContinuous;

  UILabel *sender = [UILabel new];
  sender.text = widePosts ? @"Channel Post (Wide)" : @"Bob Harris";
  sender.font = LeadFont(10.5, UIFontWeightBold);
  sender.textColor = [UIColor systemOrangeColor];

  UILabel *body = [UILabel new];
  body.text = @"Do you know what time it is? 👋";
  body.font = LeadFont(12, UIFontWeightRegular);
  body.textColor = UIColor.labelColor;
  body.numberOfLines = 2;

  UIStackView *metaRow = [UIStackView new];
  metaRow.spacing = 5;
  metaRow.alignment = UIStackViewAlignmentCenter;
  if (antiRevoke) [metaRow addArrangedSubview:[self chipWithText:@"🗑" fontSize:9 bg:[[UIColor systemRedColor] colorWithAlphaComponent:0.18] fg:UIColor.systemRedColor radius:6]];
  if (antiEdit) [metaRow addArrangedSubview:[self chipWithText:@"✏️" fontSize:9 bg:[[UIColor systemYellowColor] colorWithAlphaComponent:0.22] fg:UIColor.labelColor radius:6]];
  if (!hideTTL) [metaRow addArrangedSubview:[self chipWithText:@"🔥 1d" fontSize:8.5 bg:[[UIColor systemOrangeColor] colorWithAlphaComponent:0.18] fg:UIColor.systemOrangeColor radius:6]];
  if (!hideReactions) [metaRow addArrangedSubview:[self chipWithText:@"👍 4" fontSize:8.5 bg:[LeadTelegramBlue() colorWithAlphaComponent:0.18] fg:LeadTelegramBlue() radius:6]];
  [metaRow addArrangedSubview:[UIView new]];
  UILabel *inTime = [UILabel new];
  inTime.text = timeStr;
  inTime.font = LeadFont(9, UIFontWeightRegular);
  inTime.textColor = UIColor.secondaryLabelColor;
  [metaRow addArrangedSubview:inTime];

  UIStackView *inStack = [[UIStackView alloc] initWithArrangedSubviews:@[ sender, body, metaRow ]];
  inStack.axis = UILayoutConstraintAxisVertical;
  inStack.spacing = 3;
  inStack.translatesAutoresizingMaskIntoConstraints = NO;
  [inBubble addSubview:inStack];
  [NSLayoutConstraint activateConstraints:@[
    [inStack.topAnchor constraintEqualToAnchor:inBubble.topAnchor constant:7],
    [inStack.bottomAnchor constraintEqualToAnchor:inBubble.bottomAnchor constant:-7],
    [inStack.leadingAnchor constraintEqualToAnchor:inBubble.leadingAnchor constant:10],
    [inStack.trailingAnchor constraintEqualToAnchor:inBubble.trailingAnchor constant:-10],
  ]];

  UIStackView *inRow = [[UIStackView alloc] initWithArrangedSubviews:@[ inBubble ]];
  inRow.spacing = 6;
  inRow.alignment = UIStackViewAlignmentBottom;
  if (quickTranslate) {
    UIView *tr = [UIView new];
    tr.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.22];
    tr.layer.cornerRadius = 11;
    tr.translatesAutoresizingMaskIntoConstraints = NO;
    [tr.widthAnchor constraintEqualToConstant:22].active = YES;
    [tr.heightAnchor constraintEqualToConstant:22].active = YES;
    UIImageView *gl = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"globe"
                                                                   withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightMedium]]];
    gl.tintColor = UIColor.secondaryLabelColor;
    gl.translatesAutoresizingMaskIntoConstraints = NO;
    [tr addSubview:gl];
    [gl.centerXAnchor constraintEqualToAnchor:tr.centerXAnchor].active = YES;
    [gl.centerYAnchor constraintEqualToAnchor:tr.centerYAnchor].active = YES;
    [inRow addArrangedSubview:tr];
  }
  if (!widePosts) [inRow addArrangedSubview:[UIView new]];
  [root addArrangedSubview:inRow];

  // Sticker + outgoing bubble row
  CGFloat sSide = 26.0 + (stickerSize - 50) * 0.28; // scales 26..54 pt cleanly inside card
  UIView *stickerBox = [UIView new];
  stickerBox.backgroundColor = [[UIColor systemPurpleColor] colorWithAlphaComponent:0.2];
  stickerBox.layer.cornerRadius = 10;
  stickerBox.layer.cornerCurve = kCACornerCurveContinuous;
  stickerBox.translatesAutoresizingMaskIntoConstraints = NO;
  [stickerBox.widthAnchor constraintEqualToConstant:sSide].active = YES;
  [stickerBox.heightAnchor constraintEqualToConstant:sSide].active = YES;
  UILabel *emoji = [UILabel new];
  emoji.text = @"😎";
  emoji.font = [UIFont systemFontOfSize:MAX(16, sSide * 0.56)];
  emoji.translatesAutoresizingMaskIntoConstraints = NO;
  [stickerBox addSubview:emoji];
  [emoji.centerXAnchor constraintEqualToAnchor:stickerBox.centerXAnchor].active = YES;
  [emoji.centerYAnchor constraintEqualToAnchor:stickerBox.centerYAnchor].active = YES;
  if (stickerTS) {
    UIView *ts = [self chipWithText:(seconds ? @"10:20:42" : @"10:20") fontSize:7.5 bg:[UIColor colorWithWhite:0 alpha:0.45] fg:UIColor.whiteColor radius:5];
    ts.translatesAutoresizingMaskIntoConstraints = NO;
    [stickerBox addSubview:ts];
    [ts.trailingAnchor constraintEqualToAnchor:stickerBox.trailingAnchor constant:-2].active = YES;
    [ts.bottomAnchor constraintEqualToAnchor:stickerBox.bottomAnchor constant:-2].active = YES;
  }

  UIView *outBubble = [UIView new];
  outBubble.backgroundColor = [UIColor colorWithRed:0.33 green:0.37 blue:0.95 alpha:1.0];
  outBubble.layer.cornerRadius = 14;
  outBubble.layer.cornerCurve = kCACornerCurveContinuous;
  UILabel *outText = [UILabel new];
  outText.text = @"It's morning in Tokyo";
  outText.font = LeadFont(11.5, UIFontWeightRegular);
  outText.textColor = UIColor.whiteColor;
  UILabel *outTime = [UILabel new];
  outTime.text = [timeStr stringByAppendingString:@" ✓✓"];
  outTime.font = LeadFont(8.5, UIFontWeightRegular);
  outTime.textColor = [UIColor colorWithWhite:1 alpha:0.78];
  outTime.textAlignment = NSTextAlignmentRight;
  UIStackView *outStack = [[UIStackView alloc] initWithArrangedSubviews:@[ outText, outTime ]];
  outStack.axis = UILayoutConstraintAxisVertical;
  outStack.spacing = 1;
  outStack.translatesAutoresizingMaskIntoConstraints = NO;
  [outBubble addSubview:outStack];
  [NSLayoutConstraint activateConstraints:@[
    [outStack.topAnchor constraintEqualToAnchor:outBubble.topAnchor constant:6],
    [outStack.bottomAnchor constraintEqualToAnchor:outBubble.bottomAnchor constant:-6],
    [outStack.leadingAnchor constraintEqualToAnchor:outBubble.leadingAnchor constant:10],
    [outStack.trailingAnchor constraintEqualToAnchor:outBubble.trailingAnchor constant:-10],
  ]];

  UIStackView *midRow = [[UIStackView alloc] initWithArrangedSubviews:@[ stickerBox, [UIView new], outBubble ]];
  midRow.alignment = UIStackViewAlignmentBottom;
  midRow.spacing = 8;
  [root addArrangedSubview:midRow];

  UIView *spacer = [UIView new];
  [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];
  [root addArrangedSubview:spacer];

  // Channel bottom panel
  if (!hideBottomBtn) {
    UIView *muteBar = [self chipWithText:@"MUTE" fontSize:9.5 bg:[UIColor colorWithWhite:0.5 alpha:0.18] fg:LeadTelegramBlue() radius:10];
    muteBar.translatesAutoresizingMaskIntoConstraints = NO;
    [muteBar.heightAnchor constraintEqualToConstant:22].active = YES;
    [root addArrangedSubview:muteBar];
  }

  // Formatting panel above input
  if (toolbar) {
    UIView *fmtBar = [self chipWithText:@"B   I   U   S   </>" fontSize:10 bg:[UIColor colorWithWhite:0.5 alpha:0.18] fg:UIColor.labelColor radius:8];
    fmtBar.translatesAutoresizingMaskIntoConstraints = NO;
    [fmtBar.heightAnchor constraintEqualToConstant:20].active = YES;
    [root addArrangedSubview:fmtBar];
  }

  // Mock input bar
  UIStackView *inputRow = [UIStackView new];
  inputRow.spacing = 6;
  inputRow.alignment = UIStackViewAlignmentCenter;
  if (!noSendAs) {
    UIView *asChip = [self chipWithText:@"A" fontSize:9.5 bg:LeadTelegramBlue() fg:UIColor.whiteColor radius:10];
    [asChip.widthAnchor constraintEqualToConstant:20].active = YES;
    [asChip.heightAnchor constraintEqualToConstant:20].active = YES;
    [inputRow addArrangedSubview:asChip];
  }
  UIView *field = [UIView new];
  field.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.16];
  field.layer.cornerRadius = 11;
  field.translatesAutoresizingMaskIntoConstraints = NO;
  [field.heightAnchor constraintEqualToConstant:22].active = YES;
  UILabel *ph = [UILabel new];
  ph.text = @"Message";
  ph.font = LeadFont(10, UIFontWeightRegular);
  ph.textColor = UIColor.secondaryLabelColor;
  ph.translatesAutoresizingMaskIntoConstraints = NO;
  [field addSubview:ph];
  [ph.leadingAnchor constraintEqualToAnchor:field.leadingAnchor constant:10].active = YES;
  [ph.centerYAnchor constraintEqualToAnchor:field.centerYAnchor].active = YES;
  [inputRow addArrangedSubview:field];
  if (!hideRec) {
    UIImageView *mic = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"mic"
                                                                   withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightMedium]]];
    mic.tintColor = UIColor.secondaryLabelColor;
    [mic setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [inputRow addArrangedSubview:mic];
  }
  [root addArrangedSubview:inputRow];

  [NSLayoutConstraint activateConstraints:@[
    [root.topAnchor constraintEqualToAnchor:self.previewCanvas.topAnchor constant:10],
    [root.bottomAnchor constraintEqualToAnchor:self.previewCanvas.bottomAnchor constant:-10],
    [root.leadingAnchor constraintEqualToAnchor:self.previewCanvas.leadingAnchor constant:10],
    [root.trailingAnchor constraintEqualToAnchor:self.previewCanvas.trailingAnchor constant:-10],
  ]];

  self.captionLabel.text = [NSString stringWithFormat:@"Sticker %ld%% · %@ · %@",
      (long)stickerSize,
      seconds ? @"Seconds ON" : @"Seconds OFF",
      widePosts ? @"Wide Posts" : @"Standard Width"];
}

- (void)renderProfilePreview {
  self.previewCanvas.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor;

  BOOL isSG = LeadIsSwiftgramClient();
  BOOL showID = !isSG || SGBool(@"showProfileId", YES);
  BOOL showDC = isSG && SGBool(@"showDC", NO);
  BOOL showReg = !isSG || SGBool(@"showRegDate", YES);
  BOOL showCreated = !isSG || SGBool(@"showCreationDate", YES);
  BOOL showJoin = !isSG || SGBool(@"showJoinDate", YES);
  BOOL showLeadHash = !isSG && [[NSUserDefaults standardUserDefaults] boolForKey:kShowPeerInfo];
  BOOL showStars = [[NSUserDefaults standardUserDefaults] boolForKey:kVisualStarsEnabled];
  long long stars = [[[NSUserDefaults standardUserDefaults] objectForKey:kVisualStarsAmount] longLongValue];

  UIStackView *root = [UIStackView new];
  root.axis = UILayoutConstraintAxisVertical;
  root.spacing = 10;
  root.translatesAutoresizingMaskIntoConstraints = NO;
  [self.previewCanvas addSubview:root];

  // Header
  UIView *avatar = [UIView new];
  avatar.backgroundColor = [LeadTelegramBlue() colorWithAlphaComponent:0.22];
  avatar.layer.cornerRadius = 24;
  avatar.translatesAutoresizingMaskIntoConstraints = NO;
  [avatar.widthAnchor constraintEqualToConstant:48].active = YES;
  [avatar.heightAnchor constraintEqualToConstant:48].active = YES;
  UILabel *letter = [UILabel new];
  letter.text = @"A";
  letter.font = LeadRoundedFont(20, UIFontWeightBold);
  letter.textColor = LeadTelegramBlue();
  letter.translatesAutoresizingMaskIntoConstraints = NO;
  [avatar addSubview:letter];
  [letter.centerXAnchor constraintEqualToAnchor:avatar.centerXAnchor].active = YES;
  [letter.centerYAnchor constraintEqualToAnchor:avatar.centerYAnchor].active = YES;

  UILabel *name = [UILabel new];
  name.text = @"Alex Carter";
  name.font = LeadRoundedFont(16, UIFontWeightBold);
  UILabel *sub = [UILabel new];
  sub.text = @"@alexcarter · online";
  sub.font = LeadFont(11, UIFontWeightRegular);
  sub.textColor = LeadTelegramBlue();
  UIStackView *nameCol = [[UIStackView alloc] initWithArrangedSubviews:@[ name, sub ]];
  nameCol.axis = UILayoutConstraintAxisVertical;
  nameCol.spacing = 2;

  UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[ avatar, nameCol, [UIView new] ]];
  header.spacing = 12;
  header.alignment = UIStackViewAlignmentCenter;
  if (showLeadHash) {
    [header addArrangedSubview:[self chipWithText:@"#" fontSize:12 bg:[UIColor colorWithWhite:0.5 alpha:0.2] fg:UIColor.labelColor radius:12]];
  }
  if (showStars) {
    [header addArrangedSubview:[self chipWithText:[NSString stringWithFormat:@"★ %@", LeadPreviewFormatStars(stars)] fontSize:10.5 bg:[[UIColor systemYellowColor] colorWithAlphaComponent:0.22] fg:UIColor.systemOrangeColor radius:10]];
  }
  [root addArrangedSubview:header];

  // Metadata card
  UIView *card = [UIView new];
  card.backgroundColor = UIColor.tertiarySystemGroupedBackgroundColor;
  card.layer.cornerRadius = 12;
  card.layer.cornerCurve = kCACornerCurveContinuous;
  UIStackView *meta = [UIStackView new];
  meta.axis = UILayoutConstraintAxisVertical;
  meta.spacing = 6;
  meta.translatesAutoresizingMaskIntoConstraints = NO;
  [card addSubview:meta];

  NSMutableArray<NSArray *> *pairs = [NSMutableArray array];
  if (showID) [pairs addObject:@[ @"id", @"104829104" ]];
  if (showDC) [pairs addObject:@[ @"data center", @"DC 2 (Amsterdam)" ]];
  if (showReg) [pairs addObject:@[ @"registered", @"≈ May 2019" ]];
  if (showCreated) [pairs addObject:@[ @"created", @"14 Aug 2021" ]];
  if (showJoin) [pairs addObject:@[ @"joined chat", @"02 Mar 2024" ]];

  if (pairs.count == 0) {
    UILabel *none = [UILabel new];
    none.text = @"All profile metadata rows hidden";
    none.font = LeadFont(11.5, UIFontWeightRegular);
    none.textColor = UIColor.secondaryLabelColor;
    [meta addArrangedSubview:none];
  } else {
    for (NSArray *pair in pairs) {
      UILabel *k = [UILabel new];
      k.text = pair[0];
      k.font = LeadFont(10.5, UIFontWeightMedium);
      k.textColor = UIColor.secondaryLabelColor;
      UILabel *v = [UILabel new];
      v.text = pair[1];
      v.font = LeadFont(11.5, UIFontWeightSemibold);
      v.textColor = UIColor.labelColor;
      UIStackView *line = [[UIStackView alloc] initWithArrangedSubviews:@[ k, [UIView new], v ]];
      line.spacing = 8;
      [meta addArrangedSubview:line];
    }
  }
  [NSLayoutConstraint activateConstraints:@[
    [meta.topAnchor constraintEqualToAnchor:card.topAnchor constant:10],
    [meta.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-10],
    [meta.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:12],
    [meta.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12],
  ]];
  [root addArrangedSubview:card];
  [root addArrangedSubview:[UIView new]];

  [NSLayoutConstraint activateConstraints:@[
    [root.topAnchor constraintEqualToAnchor:self.previewCanvas.topAnchor constant:14],
    [root.bottomAnchor constraintEqualToAnchor:self.previewCanvas.bottomAnchor constant:-12],
    [root.leadingAnchor constraintEqualToAnchor:self.previewCanvas.leadingAnchor constant:14],
    [root.trailingAnchor constraintEqualToAnchor:self.previewCanvas.trailingAnchor constant:-14],
  ]];

  self.captionLabel.text = [NSString stringWithFormat:@"%lu profile field(s) visible%@",
      (unsigned long)pairs.count,
      showStars ? @" · Visual Stars ON" : @""];
}

#pragma mark - Table

- (NSInteger)sectionKindFor:(NSInteger)section {
  if (!LeadIsSwiftgramClient()) {
    return LeadPreviewSectionLeadToggles;
  }
  return section;
}

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView {
  return LeadIsSwiftgramClient() ? 3 : 1;
}

- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
  switch ([self sectionKindFor:section]) {
  case LeadPreviewSectionJump: return 1;
  case LeadPreviewSectionLeadToggles: return self.leadRows.count;
  case LeadPreviewSectionSwiftgramStatus: return self.sgStatusRows.count;
  }
  return 0;
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
  switch ([self sectionKindFor:section]) {
  case LeadPreviewSectionJump: return nil;
  case LeadPreviewSectionLeadToggles: return LeadL(@"UI_PREVIEW_SECTION_LEAD");
  case LeadPreviewSectionSwiftgramStatus: return LeadL(@"UI_PREVIEW_SECTION_SG");
  }
  return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
  LeadCell *cell = [tableView dequeueReusableCellWithIdentifier:kPreviewCellId forIndexPath:indexPath];
  NSInteger kind = [self sectionKindFor:indexPath.section];

  if (kind == LeadPreviewSectionJump) {
    [cell configureTitle:LeadL(@"UI_PREVIEW_SG_BUTTON")
                subtitle:LeadL(@"UI_PREVIEW_SG_SUBTITLE")
                  symbol:@"slider.horizontal.3"];
    [cell showValue:nil chevron:YES];
    [cell.tile setActive:YES animated:NO];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
  }

  if (kind == LeadPreviewSectionLeadToggles) {
    LeadRow *row = self.leadRows[indexPath.row];
    [cell configureTitle:row.title subtitle:nil symbol:row.symbol];
    [cell showToggle:row.isOn];
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    NSString *key = row.defaultsKey;
    __weak typeof(self) weakSelf = self;
    cell.onToggle = ^(BOOL on) {
      LeadSetBool(key, on);
      [weakSelf renderPreviewCanvas];
    };
    return cell;
  }

  NSDictionary *info = self.sgStatusRows[indexPath.row];
  BOOL active = [info[@"active"] boolValue];
  BOOL restart = [info[@"restart"] boolValue];
  [cell configureTitle:info[@"title"]
              subtitle:restart ? LeadL(@"UI_PREVIEW_RESTART_NOTE") : nil
                symbol:@"switch.2"];
  [cell showValue:info[@"value"] chevron:NO];
  [cell.tile setActive:active animated:NO];
  cell.selectionStyle = UITableViewCellSelectionStyleNone;
  return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
  [tableView deselectRowAtIndexPath:indexPath animated:YES];
  NSInteger kind = [self sectionKindFor:indexPath.section];

  if (kind == LeadPreviewSectionJump) {
    [self jumpToSwiftgramSettings];
    return;
  }
  if (kind == LeadPreviewSectionLeadToggles) {
    LeadCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    [cell.toggle setOn:!cell.toggle.on animated:YES];
    [cell.toggle sendActionsForControlEvents:UIControlEventValueChanged];
  }
}

#pragma mark - Jump to Swiftgram Settings

- (void)viewWillDisappear:(BOOL)animated {
  [super viewWillDisappear:animated];
  if (self.isBeingDismissed || self.navigationController.isBeingDismissed) {
    // If the user swiped the sheet down while jumping back and forth, bring the pill back.
    [LeadSwiftgramPreviewPill setTemporarilyHidden:NO];
  }
}

- (void)jumpToSwiftgramSettings {
  LeadSelectionHaptic();
  BOOL alreadyInSwiftgram = LeadIsCurrentlyInSwiftgramSettings();
  [LeadSwiftgramPreviewPill show];
  UIViewController *presenter = self.navigationController ?: self;
  [presenter dismissViewControllerAnimated:YES completion:^{
    if (alreadyInSwiftgram) return; // Exact scroll position already underneath!
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      if (LeadTryOpenSwiftgramSettingsRow()) return;
      UIWindow *win = LeadMainWindow();
      if (win) {
        [LeadToast showText:LeadL(@"UI_PREVIEW_SG_OPEN_ONCE") symbol:@"slider.horizontal.3" inView:win];
      }
    });
  }];
}

@end
