#import "YTUtil.h"
#import "YTStrings.h"
#import <objc/message.h>
#import <mach/mach.h>
#import <QuartzCore/QuartzCore.h>
#import "YTHttp.h"
#import "YTMetrics.h"
#import "YTSkin.h"
#import "YTTheme.h"
#import "YTVideoItem.h"
@interface NSObject (YTScreenConstructors)
- (id)initWithVideoId:(NSString *)videoId title:(NSString *)title;
- (id)initWithVideoId:(NSString *)videoId
                title:(NSString *)title
             playlist:(NSString *)playlistId;
- (id)initWithChannelId:(NSString *)channelId title:(NSString *)title;
- (id)initWithPlaylistId:(NSString *)playlistId title:(NSString *)title;
- (id)initWithItem:(id)item;
- (void)selectTab:(NSInteger)index;
@end
static dispatch_queue_t YTWorkQueue(void) {
    static dispatch_queue_t queue = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("ru.ymuratube.app.work", DISPATCH_QUEUE_CONCURRENT);
    });
    return queue;
}
void YTAsync(dispatch_block_t work) {
    dispatch_async(YTWorkQueue(), ^{
        @autoreleasepool {
            work();
        }
    });
}
void YTMain(dispatch_block_t work) {
    if ([NSThread isMainThread]) {
        work();
        return;
    }
    dispatch_async(dispatch_get_main_queue(), work);
}
CGFloat YTStatusBarHeight(void) {
    CGRect frame = [[UIApplication sharedApplication] statusBarFrame];
    return MIN(frame.size.height, frame.size.width);
}
static void YTSetFlag(id target, SEL selector, BOOL value) {
    if (![target respondsToSelector:selector]) {
        return;
    }
    void (*set)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))objc_msgSend;
    set(target, selector, value);
}
void YTUseFullScreenLayout(UIViewController *controller) {
    YTSetFlag(controller, @selector(setWantsFullScreenLayout:), YES);
    YTSetFlag(controller, @selector(setAutomaticallyAdjustsScrollViewInsets:), NO);
}
@implementation YTGeneration
- (NSInteger)next {
    @synchronized (self) {
        _current++;
        return _current;
    }
}
- (BOOL)isCurrent:(NSInteger)generation {
    @synchronized (self) {
        return generation == _current;
    }
}
@end
#pragma mark - Нажимаемый вид
@implementation YTTappableView {
    UIColor *_restingColor;
    UILongPressGestureRecognizer *_hold;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _highlights = YES;
    }
    return self;
}
- (void)setOnHold:(dispatch_block_t)block {
    _onHold = [block copy];
    if (_onHold != nil && _hold == nil) {
        _hold = [[UILongPressGestureRecognizer alloc]
            initWithTarget:self action:@selector(held:)];
        [self addGestureRecognizer:_hold];
    }
}
- (void)held:(UILongPressGestureRecognizer *)gesture {
    if ([gesture state] != UIGestureRecognizerStateBegan) {
        return;
    }
    [self restore];
    if (_onHold != nil) {
        _onHold();
    }
}
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    if (!_highlights) {
        return;
    }
    _restingColor = [self backgroundColor];
    [self setBackgroundColor:[YTTheme surfaceHover]];
}
- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [self restore];
}
- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    [self restore];
    UITouch *touch = [touches anyObject];
    CGPoint point = [touch locationInView:self];
    if (!CGRectContainsPoint([self bounds], point)) {
        return;
    }
    if (_onTap != nil) {
        _onTap();
    }
}
- (void)restore {
    if (!_highlights) {
        return;
    }
    [self setBackgroundColor:_restingColor];
    _restingColor = nil;
}
@end
#pragma mark - Потяните, чтобы обновить
static const CGFloat YTRefreshThreshold = 64;
@implementation YTRefreshHeader {
    __weak UIScrollView *_scrollView;
    dispatch_block_t _action;
    YTLoadingRing *_ring;
    UILabel *_label;
    BOOL _refreshing;
}
+ (YTRefreshHeader *)attachedTo:(UIScrollView *)scrollView action:(dispatch_block_t)action {
    YTRefreshHeader *header =
        [[YTRefreshHeader alloc] initWithFrame:CGRectMake(0, -YTRefreshThreshold,
                                                          scrollView.bounds.size.width,
                                                          YTRefreshThreshold)];
    header->_scrollView = scrollView;
    header->_action = [action copy];
    [header setAutoresizingMask:UIViewAutoresizingFlexibleWidth];
    [scrollView addSubview:header];
    return header;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    [self setBackgroundColor:[UIColor clearColor]];
    [self setUserInteractionEnabled:NO];
    _ring = [[YTLoadingRing alloc] initWithFrame:CGRectMake(0, 0, 24, 24)];
    [self addSubview:_ring];
    _label = YTLabel(YTFontRegular(12), [YTTheme mutedText], 1);
    [_label setTextAlignment:NSTextAlignmentCenter];
    [_label setText:YTLoc(@"Потяните, чтобы обновить")];
    [self addSubview:_label];
    return self;
}
- (BOOL)isRefreshing {
    return _refreshing;
}
- (void)layoutSubviews {
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    [_ring setFrame:CGRectMake(width / 2 - 12, height / 2 - 20, 24, 24)];
    [_label setFrame:CGRectMake(0, height / 2 + 8, width, 16)];
}
- (void)placeAboveContent {
    CGFloat width = [_scrollView bounds].size.width;
    if (width <= 0 || width == [self frame].size.width) {
        return;
    }
    [self setFrame:CGRectMake(0, -YTRefreshThreshold, width, YTRefreshThreshold)];
}
- (void)followScroll {
    [self placeAboveContent];
    if (_refreshing) {
        return;
    }
    CGFloat pulled = -[_scrollView contentOffset].y - [_scrollView contentInset].top;
    [_label setText:pulled >= YTRefreshThreshold
        ? YTLoc(@"Отпустите, чтобы обновить")
        : YTLoc(@"Потяните, чтобы обновить")];
}
- (void)releaseScroll {
    if (_refreshing) {
        return;
    }
    CGFloat pulled = -[_scrollView contentOffset].y - [_scrollView contentInset].top;
    if (pulled < YTRefreshThreshold) {
        return;
    }
    _refreshing = YES;
    [YTHttp dropMemoryCache];
    [_label setText:YTLoc(@"Обновляем…")];
    [_ring start];
    UIEdgeInsets insets = [_scrollView contentInset];
    insets.top += YTRefreshThreshold;
    [UIView animateWithDuration:0.2 animations:^{
        [_scrollView setContentInset:insets];
    }];
    if (_action != nil) {
        _action();
    }
}
- (void)finish {
    if (!_refreshing) {
        return;
    }
    _refreshing = NO;
    [_ring stop];
    UIEdgeInsets insets = [_scrollView contentInset];
    insets.top -= YTRefreshThreshold;
    [UIView animateWithDuration:0.2 animations:^{
        [_scrollView setContentInset:insets];
    }];
}
@end
#pragma mark - Переходы
static UINavigationController *YTNavControllerRef = nil;
@implementation YTNav
+ (UINavigationController *)controller {
    return YTNavControllerRef;
}
+ (void)setController:(UINavigationController *)controller {
    YTNavControllerRef = controller;
}
+ (void)push:(UIViewController *)screen {
    if (screen == nil) {
        return;
    }
    [YTNavControllerRef pushViewController:screen animated:YES];
}
+ (void)pop {
    [YTNavControllerRef popViewControllerAnimated:YES];
}
+ (BOOL)contains:(UIViewController *)screen {
    if (screen == nil) {
        return NO;
    }
    return [[YTNavControllerRef viewControllers] containsObject:screen];
}
+ (void)popTo:(UIViewController *)screen {
    if (![self contains:screen]) {
        return;
    }
    [YTNavControllerRef popToViewController:screen animated:YES];
}
+ (void)openVideo:(NSString *)videoId title:(NSString *)title {
    [self openVideo:videoId title:title playlist:nil];
}
+ (void)openVideo:(NSString *)videoId
            title:(NSString *)title
         playlist:(NSString *)playlistId {
    [self openVideo:videoId title:title playlist:playlistId resumeAt:0];
}
+ (void)openVideo:(NSString *)videoId
            title:(NSString *)title
         playlist:(NSString *)playlistId
         resumeAt:(NSTimeInterval)resumeAt {
    if ([videoId length] == 0) {
        return;
    }
    Class player = NSClassFromString(@"YTPlayerViewController");
    if (player == nil) {
        NSLog(@"[YouTube/Навигация] Нет класса плеера");
        return;
    }
    UIViewController *screen = [[player alloc] initWithVideoId:videoId
                                                          title:title
                                                       playlist:playlistId];
    if (resumeAt > 0) {
        [screen setValue:[NSNumber numberWithDouble:resumeAt] forKey:@"resumeAt"];
    }
    [self push:screen];
}
+ (void)openShort:(YTVideoItem *)item {
    if ([[item videoId] length] == 0) {
        return;
    }
    Class screen = NSClassFromString(@"YTShortsScreen");
    if (screen == nil) {
        NSLog(@"[YouTube/Навигация] Нет класса листалки — открываем страницей");
        [self openVideo:[item videoId] title:[item title]];
        return;
    }
    [self push:[[screen alloc] initWithItem:item]];
}
+ (void)selectTab:(NSInteger)index {
    UIViewController *shell = [[YTNavControllerRef viewControllers] count] > 0
        ? [[YTNavControllerRef viewControllers] objectAtIndex:0]
        : nil;
    if (![shell respondsToSelector:@selector(selectTab:)]) {
        return;
    }
    [YTNavControllerRef popToRootViewControllerAnimated:YES];
    [shell selectTab:index];
}
+ (void)openChannel:(NSString *)channelId title:(NSString *)title {
    if ([channelId length] == 0) {
        return;
    }
    Class channel = NSClassFromString(@"YTChannelViewController");
    if (channel == nil) {
        return;
    }
    UIViewController *screen = [[channel alloc] initWithChannelId:channelId title:title];
    [self push:screen];
}
+ (void)openPlaylist:(NSString *)playlistId title:(NSString *)title {
    if ([playlistId length] == 0) {
        return;
    }
    Class playlist = NSClassFromString(@"YTPlaylistViewController");
    if (playlist == nil) {
        return;
    }
    UIViewController *screen = [[playlist alloc] initWithPlaylistId:playlistId title:title];
    [self push:screen];
}
@end
@implementation YTNavigationController
- (void)viewDidLoad {
    [super viewDidLoad];
    if (![self respondsToSelector:@selector(interactivePopGestureRecognizer)]) {
        return;
    }
    id gesture = [self interactivePopGestureRecognizer];
    [gesture setEnabled:NO];
}
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation {
    UIViewController *top = [self topViewController];
    if (top != nil) {
        return [top shouldAutorotateToInterfaceOrientation:orientation];
    }
    return [super shouldAutorotateToInterfaceOrientation:orientation];
}
- (BOOL)shouldAutorotate {
    UIViewController *top = [self topViewController];
    if ([top respondsToSelector:@selector(shouldAutorotate)]) {
        return [top shouldAutorotate];
    }
    return YES;
}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    UIViewController *top = [self topViewController];
    if ([top respondsToSelector:@selector(supportedInterfaceOrientations)]) {
        return [top supportedInterfaceOrientations];
    }
    return [super supportedInterfaceOrientations];
}
@end
#pragma mark - Кольцо ожидания
@implementation YTLoadingRing {
    CAShapeLayer *_arc;
    BOOL _running;
    UIActivityIndicatorView *_spokes;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    [self setBackgroundColor:[UIColor clearColor]];
    [self setUserInteractionEnabled:NO];
    _arc = [CAShapeLayer layer];
    [_arc setFillColor:NULL];
    [_arc setLineCap:kCALineCapRound];
    [[self layer] addSublayer:_arc];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];
    CGFloat side = MIN(box.size.width, box.size.height);
    CGFloat width = MAX(2, side / 10);
    CGFloat radius = (side - width) / 2;
    [_arc setFrame:box];
    [_arc setLineWidth:width];
    [_spokes setCenter:CGPointMake(box.size.width / 2, box.size.height / 2)];
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddArc(path, NULL,
                 box.size.width / 2, box.size.height / 2, radius,
                 -M_PI_2, -M_PI_2 + M_PI * 2, NO);
    [_arc setPath:path];
    CGPathRelease(path);
}
- (void)useSpokes:(BOOL)wanted {
    if (wanted && _spokes == nil) {
        CGFloat side = MIN([self bounds].size.width, [self bounds].size.height);
        _spokes = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:
            (side > 32 ? UIActivityIndicatorViewStyleWhiteLarge
                       : UIActivityIndicatorViewStyleWhite)];
        [_spokes setHidesWhenStopped:YES];
        [self addSubview:_spokes];
        [self setNeedsLayout];
    }
    if (_spokes != nil) {
        [_spokes setColor:[YTTheme isDark] ? [UIColor whiteColor]
                                           : [UIColor darkGrayColor]];
    }
    [_arc setHidden:wanted];
    if (!wanted) {
        [_spokes stopAnimating];
    }
}
- (void)start {
    [self setHidden:NO];
    [self useSpokes:[YTSkin isClassic]];
    if ([YTSkin isClassic]) {
        [_spokes startAnimating];
        _running = YES;
        return;
    }
    [_arc setStrokeColor:[[YTTheme loadingRing] CGColor]];
    if (_running) {
        return;
    }
    _running = YES;
    CAKeyframeAnimation *sweep =
        [CAKeyframeAnimation animationWithKeyPath:@"strokeEnd"];
    [sweep setValues:[NSArray arrayWithObjects:
        [NSNumber numberWithDouble:0.122],
        [NSNumber numberWithDouble:0.772],
        [NSNumber numberWithDouble:0.772],
        nil]];
    CAKeyframeAnimation *tail =
        [CAKeyframeAnimation animationWithKeyPath:@"strokeStart"];
    [tail setValues:[NSArray arrayWithObjects:
        [NSNumber numberWithDouble:0.0],
        [NSNumber numberWithDouble:0.0],
        [NSNumber numberWithDouble:0.65],
        nil]];
    NSArray *times = [NSArray arrayWithObjects:
        [NSNumber numberWithDouble:0.0],
        [NSNumber numberWithDouble:0.5],
        [NSNumber numberWithDouble:1.0],
        nil];
    NSArray *easing = [NSArray arrayWithObjects:
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
        nil];
    [sweep setKeyTimes:times];
    [tail setKeyTimes:times];
    [sweep setTimingFunctions:easing];
    [tail setTimingFunctions:easing];
    [sweep setDuration:1.35];
    [tail setDuration:1.35];
    [sweep setRepeatCount:HUGE_VALF];
    [tail setRepeatCount:HUGE_VALF];
    CAKeyframeAnimation *spin =
        [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    NSArray *turns = [NSArray arrayWithObjects:
        [NSNumber numberWithDouble:0.00 * 2 * M_PI],
        [NSNumber numberWithDouble:0.60 * 2 * M_PI],
        [NSNumber numberWithDouble:1.25 * 2 * M_PI],
        [NSNumber numberWithDouble:1.85 * 2 * M_PI],
        [NSNumber numberWithDouble:2.50 * 2 * M_PI],
        [NSNumber numberWithDouble:3.10 * 2 * M_PI],
        [NSNumber numberWithDouble:3.75 * 2 * M_PI],
        [NSNumber numberWithDouble:4.35 * 2 * M_PI],
        nil];
    [spin setValues:turns];
    [spin setKeyTimes:[NSArray arrayWithObjects:
        [NSNumber numberWithDouble:0.00],
        [NSNumber numberWithDouble:0.25],
        [NSNumber numberWithDouble:0.25],
        [NSNumber numberWithDouble:0.50],
        [NSNumber numberWithDouble:0.50],
        [NSNumber numberWithDouble:0.75],
        [NSNumber numberWithDouble:0.75],
        [NSNumber numberWithDouble:1.00],
        nil]];
    [spin setCalculationMode:kCAAnimationLinear];
    [spin setDuration:5.4];
    [spin setRepeatCount:HUGE_VALF];
    [spin setRemovedOnCompletion:NO];
    [sweep setRemovedOnCompletion:NO];
    [tail setRemovedOnCompletion:NO];
    [_arc addAnimation:spin forKey:@"spin"];
    [_arc addAnimation:sweep forKey:@"sweep"];
    [_arc addAnimation:tail forKey:@"tail"];
}
- (void)stop {
    [_spokes stopAnimating];
    _running = NO;
    [_arc removeAllAnimations];
    [self setHidden:YES];
}
@end
#pragma mark - Состояние экрана
@implementation YTStatusView {
    YTLoadingRing *_ring;
    UIImageView *_picture;
    UILabel *_title;
    UILabel *_hint;
    YTPillView *_buttonFill;
    UIButton *_button;
    dispatch_block_t _actionBlock;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    [self setBackgroundColor:[UIColor clearColor]];
    [self setUserInteractionEnabled:NO];
    _ring = [[YTLoadingRing alloc] initWithFrame:CGRectMake(0, 0, 42, 42)];
    [self addSubview:_ring];
    _picture = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_picture setContentMode:UIViewContentModeScaleAspectFit];
    [_picture setHidden:YES];
    [self addSubview:_picture];
    _title = YTLabel(YTFontSemiBold(22), [YTTheme primaryText], 0);
    [_title setTextAlignment:NSTextAlignmentCenter];
    [self addSubview:_title];
    _hint = YTLabel(YTFontRegular(16), [YTTheme secondaryText], 0);
    [_hint setTextAlignment:NSTextAlignmentCenter];
    [self addSubview:_hint];
    [self setHidden:YES];
    return self;
}
- (void)layoutSubviews {
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;
    [_ring setFrame:CGRectMake(width / 2 - 21, height / 2 - 21, 42, 42)];
    if ([_picture isHidden]) {
        [_title setFrame:CGRectMake(24, height / 2 - 40, width - 48, 80)];
        [_hint setFrame:CGRectZero];
        return;
    }
    CGFloat pictureSide = 170;
    CGFloat textWidth = MIN(340, width - 64);
    CGFloat titleHeight = YTTextHeight([_title text], [_title font], textWidth, 0);
    CGFloat hintHeight = YTTextHeight([_hint text], [_hint font], textWidth, 0);
    CGFloat buttonHeight = _button != nil ? 44 : 0;
    CGFloat total = pictureSide + 20 + titleHeight + 8 + hintHeight
                  + (buttonHeight > 0 ? 22 + buttonHeight : 0);
    if (total > height) {
        pictureSide -= (total - height);
        if (pictureSide < 56) {
            pictureSide = 0;
        }
        total = pictureSide + (pictureSide > 0 ? 20 : 0) + titleHeight + 8 + hintHeight
              + (buttonHeight > 0 ? 22 + buttonHeight : 0);
    }
    CGFloat y = (height - total) / 2;
    if (y < 0) { y = 0; }
    [_picture setFrame:CGRectMake((width - pictureSide) / 2, y, pictureSide, pictureSide)];
    if (pictureSide > 0) {
        y += pictureSide + 20;
    }
    [_title setFrame:CGRectMake((width - textWidth) / 2, y, textWidth, titleHeight)];
    y += titleHeight + 8;
    [_hint setFrame:CGRectMake((width - textWidth) / 2, y, textWidth, hintHeight)];
    y += hintHeight + 22;
    if (_button != nil) {
        CGSize titleSize = [[_button titleForState:UIControlStateNormal]
            sizeWithFont:[[_button titleLabel] font]];
        CGFloat buttonWidth = MAX(150, ceil(titleSize.width) + 36);
        CGRect box = CGRectMake((width - buttonWidth) / 2, y, buttonWidth, buttonHeight);
        [_buttonFill setFrame:box];
        [_button setFrame:box];
    }
}
- (void)showBusy {
    [self setHidden:NO];
    [self setUserInteractionEnabled:NO];
    [_picture setHidden:YES];
    [_title setText:nil];
    [_hint setText:nil];
    [_buttonFill setHidden:YES];
    [_button setHidden:YES];
    [_ring start];
}
- (void)showMessage:(NSString *)message {
    [self setHidden:NO];
    [self setUserInteractionEnabled:NO];
    [_ring stop];
    [_picture setHidden:YES];
    [_buttonFill setHidden:YES];
    [_button setHidden:YES];
    [_title setFont:YTFontRegular(14)];
    [_title setTextColor:[YTTheme mutedText]];
    [_title setText:message];
    [_hint setText:nil];
    _actionBlock = nil;
    [self setNeedsLayout];
}
- (void)showOffline:(NSString *)title
               hint:(NSString *)hint
        actionTitle:(NSString *)actionTitle
             action:(dispatch_block_t)action {
    [self setHidden:NO];
    [self setUserInteractionEnabled:YES];
    [_ring stop];
    [_picture setImage:YTImage(@"failed_loading")];
    [_picture setHidden:NO];
    [_title setFont:YTFontSemiBold(22)];
    [_title setTextColor:[YTTheme primaryText]];
    [_title setText:title];
    [_hint setTextColor:[YTTheme secondaryText]];
    [_hint setText:hint];
    if ([actionTitle length] > 0 && action != NULL) {
        if (_button == nil) {
            _buttonFill = [[YTPillView alloc] initWithFrame:CGRectZero];
            [_buttonFill setCornerRadius:22];
            [self addSubview:_buttonFill];
            _button = [UIButton buttonWithType:UIButtonTypeCustom];
            [_button addTarget:self
                        action:@selector(actionTapped)
              forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:_button];
        }
        [_buttonFill setFillColor:[YTTheme accentBlue]];
        [_buttonFill setHidden:NO];
        [[_button titleLabel] setFont:YTFontSemiBold(16)];
        [_button setTitle:actionTitle forState:UIControlStateNormal];
        [_button setTitleColor:[YTTheme primaryActionForeground] forState:UIControlStateNormal];
        [_button setHidden:NO];
        _actionBlock = [action copy];
    } else {
        [_buttonFill setHidden:YES];
        [_button setHidden:YES];
        _actionBlock = nil;
    }
    [self setNeedsLayout];
}
- (void)actionTapped {
    if (_actionBlock != nil) {
        _actionBlock();
    }
}
- (void)hide {
    [self setHidden:YES];
    [_ring stop];
    [_buttonFill setHidden:YES];
    [_button setHidden:YES];
    _actionBlock = nil;
}
@end
#pragma mark - Страницы
@implementation YTPager {
    BOOL _busy;
}
- (BOOL)hasMore {
    return [_token length] > 0;
}
- (void)reset {
    _token = nil;
    _busy = NO;
}
- (BOOL)claimOn:(UIScrollView *)scrollView {
    if (_busy || ![self hasMore]) {
        return NO;
    }
    CGFloat height = [scrollView bounds].size.height;
    CGFloat bottom = [scrollView contentSize].height - height;
    if (bottom <= 0 || [scrollView contentOffset].y < bottom - height) {
        return NO;
    }
    _busy = YES;
    return YES;
}
- (BOOL)claimIfShort:(UIScrollView *)scrollView {
    if (_busy || ![self hasMore]) {
        return NO;
    }
    if ([scrollView contentSize].height > [scrollView bounds].size.height) {
        return NO;
    }
    _busy = YES;
    return YES;
}
- (BOOL)claimSidewaysOn:(UIScrollView *)scrollView {
    if (_busy || ![self hasMore]) {
        return NO;
    }
    CGFloat width = [scrollView bounds].size.width;
    CGFloat edge = [scrollView contentSize].width - width;
    if (edge <= 0 || [scrollView contentOffset].x < edge - width) {
        return NO;
    }
    _busy = YES;
    return YES;
}
- (void)finish {
    _busy = NO;
}
@end
NSString *const YTReleaseHeavyNotification = @"YTReleaseHeavy";
static volatile BOOL YTTightMemoryAsked = NO;
BOOL YTTightMemory(void) {
    static BOOL small = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        small = [[NSProcessInfo processInfo] physicalMemory] < 300ULL * 1024 * 1024;
    });
    return small || YTTightMemoryAsked;
}
void YTSetTightMemory(void) {
    YTTightMemoryAsked = YES;
}
double YTResidentMegabytes(void) {
    struct task_basic_info info;
    mach_msg_type_number_t count = TASK_BASIC_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_BASIC_INFO, (task_info_t)&info, &count) != KERN_SUCCESS) {
        return -1;
    }
    return (double)info.resident_size / (1024.0 * 1024.0);
}
__attribute__((constructor)) static void YTDropOldWatchProgress(void) {
    NSUserDefaults *store = [NSUserDefaults standardUserDefaults];
    if ([store objectForKey:@"YTWatchProgress"] != nil) {
        [store removeObjectForKey:@"YTWatchProgress"];
    }
}
@implementation YTShare
static id YTSharePopover = nil;
+ (void)presentSheet:(id)sheet from:(UIView *)anchor in:(UIViewController *)host {
    if (sheet == nil || host == nil) {
        return;
    }
    if (UI_USER_INTERFACE_IDIOM() != UIUserInterfaceIdiomPad) {
        [host presentViewController:sheet animated:YES completion:nil];
        return;
    }
    if ([sheet respondsToSelector:@selector(popoverPresentationController)]) {
        id popover = [sheet popoverPresentationController];
        if (popover != nil) {
            [popover setSourceView:(anchor != nil ? anchor : [host view])];
            [popover setSourceRect:(anchor != nil
                ? [anchor bounds] : CGRectMake(CGRectGetMidX([[host view] bounds]),
                                               CGRectGetMidY([[host view] bounds]), 1, 1))];
        }
        [host presentViewController:sheet animated:YES completion:nil];
        return;
    }
    Class popoverClass = NSClassFromString(@"UIPopoverController");
    if (popoverClass == nil) {
        return;
    }
    YTSharePopover = [[popoverClass alloc] initWithContentViewController:sheet];
    UIView *source = (anchor != nil) ? anchor : [host view];
    [YTSharePopover presentPopoverFromRect:[source bounds]
                                    inView:source
                  permittedArrowDirections:UIPopoverArrowDirectionAny
                                  animated:YES];
}
@end
