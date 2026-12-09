#import "YTShellViewController.h"

#import <QuartzCore/QuartzCore.h>

#import "YTStrings.h"

#import "YTAccountSheet.h"
#import "YTApi.h"
#import "YTAuth.h"
#import "YTImageLoader.h"
#import "YTMAudioEngine.h"
#import "YTMExploreView.h"
#import "YTMHomeView.h"
#import "YTMLibraryView.h"
#import "YTMMiniPlayerBar.h"
#import "YTMNowPlayingViewController.h"
#import "YTMSearchViewController.h"
#import "YTMusicApi.h"
#import "YTJson.h"
#import "YTMetrics.h"
#import "YTRoundedImageView.h"
#import "YTSettings.h"
#import "YTSimpleScreens.h"
#import "YTTheme.h"
#import "YTUtil.h"
#import "YTWebAuth.h"

#pragma mark - Кнопка нижней панели

@interface YTMTabButton : YTTappableView

@property (nonatomic, copy) NSString *iconName;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, assign) BOOL selected;

- (void)applyTheme;

@end

@implementation YTMTabButton {
    UIImageView *_icon;
    UILabel *_label;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }

    [self setHighlights:NO];

    _icon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_icon setContentMode:UIViewContentModeScaleAspectFit];
    [_icon setUserInteractionEnabled:NO];
    [self addSubview:_icon];

    _label = YTLabel(YTFontRegular(11), [YTTheme primaryText], 1);
    [_label setTextAlignment:NSTextAlignmentCenter];
    [self addSubview:_label];

    return self;
}

- (void)setTitle:(NSString *)title {
    _title = [title copy];
    [_label setText:title];
}

- (void)setSelected:(BOOL)selected {
    _selected = selected;
    [self applyTheme];
}

- (void)setIconName:(NSString *)iconName {
    _iconName = [iconName copy];
    [self applyTheme];
}

- (void)applyTheme {
    UIColor *tint = _selected ? [YTTheme primaryText] : [YTTheme mutedText];
    [_label setTextColor:tint];
    [_label setFont:_selected ? YTFontMedium(11) : YTFontRegular(11)];

    NSString *name = _selected ? [_iconName stringByAppendingString:@"_on"] : _iconName;
    [_icon setImage:YTTintedImage(YTImage(name), tint)];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];

    CGFloat labelHeight = 14;
    CGFloat total = 24 + 2 + labelHeight;
    CGFloat top = floor((box.size.height - total) / 2.0);

    [_icon setFrame:CGRectMake(floor((box.size.width - 24) / 2.0), top, 24, 24)];
    [_label setFrame:CGRectMake(0, top + 26, box.size.width, labelHeight)];
}

@end


#pragma mark - Оболочка YouTube Music

@implementation YTShellViewController {
    CAGradientLayer *_homeAmbient;
    UIView *_navBar;
    UIImageView *_wordmark;
    YTTappableView *_searchButton;
    UIImageView *_searchIcon;
    YTTappableView *_accountButton;
    YTRoundedImageView *_accountAvatar;
    UIImageView *_accountIcon;

    UIView *_content;
    NSArray *_sections;

    YTMMiniPlayerBar *_miniPlayer;

    UIView *_tabBarDivider;
    UIView *_tabBar;
    NSArray *_tabs;

    NSInteger _selected;
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation {
    if (orientation == UIInterfaceOrientationPortraitUpsideDown) {
        return UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad;
    }
    return YES;
}

- (void)loadView {
    YTUseFullScreenLayout(self);
    [super loadView];

    [[self view] setBackgroundColor:[YTTheme background]];

    _homeAmbient = [CAGradientLayer layer];
    [_homeAmbient setColors:@[
        (id)[YTColor(0xFF153E47) CGColor],
        (id)[YTColor(0xFF0A1B20) CGColor],
        (id)[YTColor(0xFF030303) CGColor]
    ]];
    [_homeAmbient setLocations:@[@0.0, @0.45, @1.0]];
    [[[self view] layer] insertSublayer:_homeAmbient atIndex:0];

    [self buildNavBar];

    _content = [[UIView alloc] initWithFrame:CGRectZero];
    [_content setBackgroundColor:[UIColor clearColor]];
    [[self view] addSubview:_content];

    _miniPlayer = [[YTMMiniPlayerBar alloc] initWithFrame:CGRectZero];
    __weak YTShellViewController *weakSelf = self;
    [_miniPlayer setOnExpand:^{
        [YTMNowPlayingViewController presentFrom:weakSelf];
    }];
    [[self view] addSubview:_miniPlayer];

    [self buildTabBar];
    [self buildSections];

    [self applyTheme];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(themeChanged)
                                                 name:YTThemeChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(authChanged)
                                                 name:YTAuthChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(authChanged)
                                                 name:YTWebAuthChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(audioChanged)
                                                 name:YTMAudioStateChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(statusBarFrameChanged)
                                                 name:UIApplicationDidChangeStatusBarFrameNotification
                                               object:nil];

    [self selectTab:0];
    [self refreshAccountIcon];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildNavBar {
    _navBar = [[UIView alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_navBar];

    _wordmark = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_wordmark setContentMode:UIViewContentModeScaleAspectFit];
    [_wordmark setUserInteractionEnabled:NO];
    [_navBar addSubview:_wordmark];

    _searchButton = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_searchButton setHighlights:YES];
    _searchIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_searchIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_searchIcon setUserInteractionEnabled:NO];
    [_searchButton addSubview:_searchIcon];
    [_searchButton setOnTap:^{
        [YTNav push:[[YTMSearchViewController alloc] init]];
    }];
    [_navBar addSubview:_searchButton];

    _accountButton = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_accountButton setHighlights:YES];
    _accountAvatar = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_accountAvatar setCircular:YES];
    [_accountAvatar setPlaceholderColor:[YTTheme surface]];
    [_accountAvatar setUserInteractionEnabled:NO];
    [_accountButton addSubview:_accountAvatar];

    _accountIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_accountIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_accountIcon setUserInteractionEnabled:NO];
    [_accountButton addSubview:_accountIcon];

    __weak YTShellViewController *weakSelf = self;
    [_accountButton setOnTap:^{
        [YTNav push:[[YTSettingsViewController alloc] init]];
    }];
    [_accountButton setOnHold:^{
        [YTAccountSheet openIn:[weakSelf view]];
    }];
    [_navBar addSubview:_accountButton];
}

- (void)buildTabBar {
    _tabBarDivider = [[UIView alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_tabBarDivider];

    _tabBar = [[UIView alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_tabBar];

    NSArray *icons = @[@"ytm_tab_home", @"ytm_tab_explore", @"ytm_tab_library"];
    NSArray *titles = @[YTLoc(@"Главная"), YTLoc(@"Навигатор"), YTLoc(@"Библиотека")];

    NSMutableArray *buttons = [NSMutableArray array];
    __weak YTShellViewController *weakSelf = self;

    for (NSUInteger i = 0; i < [icons count]; i++) {
        YTMTabButton *button = [[YTMTabButton alloc] initWithFrame:CGRectZero];
        [button setIconName:[icons objectAtIndex:i]];
        [button setTitle:[titles objectAtIndex:i]];

        NSInteger index = (NSInteger)i;
        [button setOnTap:^{ [weakSelf selectTab:index]; }];

        [_tabBar addSubview:button];
        [buttons addObject:button];
    }

    _tabs = buttons;
}

- (void)buildSections {
    _sections = @[
        [[YTMHomeView alloc] initWithFrame:CGRectZero],
        [[YTMExploreView alloc] initWithFrame:CGRectZero],
        [[YTMLibraryView alloc] initWithFrame:CGRectZero]
    ];

    for (UIView *section in _sections) {
        [section setHidden:YES];
        [_content addSubview:section];
    }
}

- (void)selectTab:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)[_sections count]) {
        return;
    }

    _selected = index;

    for (NSUInteger i = 0; i < [_sections count]; i++) {
        BOOL active = ((NSInteger)i == index);
        UIView *section = [_sections objectAtIndex:i];
        [section setHidden:!active];
        [[_tabs objectAtIndex:i] setSelected:active];
    }

    [_homeAmbient setHidden:(index != 0)];
    [_navBar setBackgroundColor:(index == 0) ? [UIColor clearColor] : [YTTheme background]];

    [[self view] setNeedsLayout];

    UIView *section = [_sections objectAtIndex:(NSUInteger)index];
    if ([section respondsToSelector:@selector(activate)]) {
        [section performSelector:@selector(activate)];
    }
}

#pragma mark Аккаунт и события

- (void)authChanged {
    [self refreshAccountIcon];
}

- (void)audioChanged {
    [[self view] setNeedsLayout];
}

- (void)refreshAccountIcon {
    BOOL signedIn = [YTWebAuth isSignedIn] || [YTAuth isSignedIn];
    if (!signedIn) {
        [_accountAvatar setHidden:YES];
        [_accountIcon setHidden:NO];
        return;
    }

    YTAsync(^{
        NSString *avatar = nil;
        if ([YTWebAuth isSignedIn]) {
            NSDictionary *menu = [YTMusicApi post:@"account/account_menu" body:@{} queryString:nil ttl:300];
            NSDictionary *header = [YTJson findFirst:@"activeAccountHeaderRenderer" in:menu limit:2000];
            if (header != nil) {
                NSDictionary *photo = [YTJson objectIn:header key:@"accountPhoto"];
                avatar = [YTMusicApi bestThumb:photo];
            }
        }
        if ([avatar length] == 0 && [YTAuth isSignedIn]) {
            avatar = [YTApi accountAvatarUrl];
        }

        YTMain(^{
            if ([avatar length] > 0) {
                [_accountAvatar setHidden:NO];
                [_accountIcon setHidden:YES];
                [YTImageLoader loadInto:_accountAvatar url:avatar targetWidth:56];
            } else {
                [_accountAvatar setHidden:YES];
                [_accountIcon setHidden:NO];
            }
        });
    });
}

#pragma mark Тема и раскладка

- (void)themeChanged {
    YTIconCacheDrop();
    [self applyTheme];

    for (UIView *section in _sections) {
        if ([section respondsToSelector:@selector(applyTheme)]) {
            [section performSelector:@selector(applyTheme)];
        }
    }
}

- (void)applyTheme {
    [[self view] setBackgroundColor:[YTTheme background]];
    [_navBar setBackgroundColor:(_selected == 0) ? [UIColor clearColor] : [YTTheme background]];
    [_homeAmbient setHidden:(_selected != 0)];

    UIImage *logo = YTImage(@"ytm_logo");
    if (![YTTheme isDark] && logo != nil) {
        logo = YTTintedImage(logo, [YTTheme primaryText]);
    }
    [_wordmark setImage:logo];
    [_searchIcon setImage:YTTintedImage(YTImage(@"ytm_search"), [YTTheme primaryText])];
    [_accountIcon setImage:YTTintedImage(YTImage(@"ytm_settings"), [YTTheme primaryText])];
    [_accountAvatar setPlaceholderColor:[YTTheme surface]];

    [_tabBar setBackgroundColor:[YTTheme isDark] ? YTColor(0x161616) : [YTTheme surface]];
    [_tabBarDivider setBackgroundColor:[YTTheme divider]];
    [_miniPlayer applyTheme];

    for (YTMTabButton *button in _tabs) {
        [button applyTheme];
    }

    [[UIApplication sharedApplication] setStatusBarStyle:[YTTheme statusBarStyle]];
}

- (void)statusBarFrameChanged {
    [[self view] setNeedsLayout];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];

    CGRect bounds = [[self view] bounds];
    CGFloat top = YTStatusBarHeight();

    [_homeAmbient setFrame:CGRectMake(0, 0, bounds.size.width, MIN((CGFloat)380, bounds.size.height))];

    [_navBar setFrame:CGRectMake(0, top, bounds.size.width, YTNavBarHeight)];

    UIImage *logo = [_wordmark image];
    CGFloat logoH = 26;
    CGFloat logoW = 120;
    if (logo != nil && [logo size].height > 0) {
        logoW = [logo size].width * logoH / [logo size].height;
    }
    [_wordmark setFrame:CGRectMake(16, (YTNavBarHeight - logoH) / 2.0, logoW, logoH)];

    CGFloat btnSide = 40;
    [_accountButton setFrame:CGRectMake(bounds.size.width - 12 - btnSide,
                                        (YTNavBarHeight - btnSide) / 2.0, btnSide, btnSide)];
    [_accountAvatar setFrame:CGRectMake(6, 6, 28, 28)];
    [_accountIcon setFrame:CGRectMake(8, 8, 24, 24)];

    [_searchButton setFrame:CGRectMake(CGRectGetMinX([_accountButton frame]) - btnSide - 4,
                                       (YTNavBarHeight - btnSide) / 2.0, btnSide, btnSide)];
    [_searchIcon setFrame:CGRectMake(8, 8, 24, 24)];

    CGFloat tabTop = bounds.size.height - YTTabBarHeight;
    [_tabBarDivider setFrame:CGRectMake(0, tabTop - 1, bounds.size.width, 1)];
    [_tabBar setFrame:CGRectMake(0, tabTop, bounds.size.width, YTTabBarHeight)];

    CGFloat tabWidth = bounds.size.width / MAX(1, [_tabs count]);
    for (NSUInteger i = 0; i < [_tabs count]; i++) {
        YTMTabButton *b = [_tabs objectAtIndex:i];
        [b setFrame:CGRectMake(tabWidth * i, 0, tabWidth, YTTabBarHeight)];
    }

    BOOL hasMini = [[YTMAudioEngine shared] hasActiveTrack];
    CGFloat miniH = hasMini ? YTMMiniPlayerBarHeight : 0;
    [_miniPlayer setHidden:!hasMini];
    if (hasMini) {
        [_miniPlayer setFrame:CGRectMake(0, tabTop - 1 - miniH, bounds.size.width, miniH)];
    }

    CGFloat contentTop = top + YTNavBarHeight;
    CGFloat contentBottom = YTTabBarHeight + 1 + miniH;
    [_content setFrame:CGRectMake(0, contentTop, bounds.size.width,
                                  MAX(0, bounds.size.height - contentTop - contentBottom))];

    for (UIView *section in _sections) {
        [section setFrame:[_content bounds]];
    }
}

@end
