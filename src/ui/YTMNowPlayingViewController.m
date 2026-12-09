#import "YTMNowPlayingViewController.h"

#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

#import "YTImageLoader.h"
#import "YTMAudioEngine.h"
#import "YTMModels.h"
#import "YTMusicApi.h"
#import "YTMetrics.h"
#import "YTMViews.h"
#import "YTRoundedImageView.h"
#import "YTTheme.h"
#import "YTUtil.h"

static NSString *YTMFormatTime(NSTimeInterval sec) {
    if (isnan(sec) || isinf(sec) || sec < 0) {
        sec = 0;
    }
    NSInteger total = (NSInteger)floor(sec);
    NSInteger h = total / 3600;
    NSInteger m = (total % 3600) / 60;
    NSInteger s = total % 60;
    if (h > 0) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)h, (long)m, (long)s];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)m, (long)s];
}

static UIColor *YTMDominantDarkColor(UIImage *image) {
    if (image == nil || [image CGImage] == NULL) {
        return YTColor(0x182334);
    }

    const int side = 8;
    unsigned char raw[8 * 8 * 4];
    memset(raw, 0, sizeof(raw));

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(raw, side, side, 8, side * 4, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (ctx == NULL) {
        return YTColor(0x182334);
    }

    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
    CGContextDrawImage(ctx, CGRectMake(0, 0, side, side), [image CGImage]);
    CGContextRelease(ctx);

    double bestScore = -1.0;
    double bestR = 0.14, bestG = 0.16, bestB = 0.22;

    for (int i = 0; i < side * side; i++) {
        double r = raw[i * 4 + 0] / 255.0;
        double g = raw[i * 4 + 1] / 255.0;
        double b = raw[i * 4 + 2] / 255.0;
        double mx = MAX(r, MAX(g, b));
        double mn = MIN(r, MIN(g, b));
        double sat = (mx > 0.01) ? (mx - mn) / mx : 0.0;
        double lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        double score = sat * 2.2 + (1.0 - fabs(lum - 0.45));
        if (score > bestScore) {
            bestScore = score;
            bestR = r;
            bestG = g;
            bestB = b;
        }
    }

    double maxComp = MAX(bestR, MAX(bestG, bestB));
    double scale = (maxComp > 0.05) ? MIN(1.0, 0.34 / maxComp) : 1.0;
    bestR = MAX(0.06, bestR * scale);
    bestG = MAX(0.06, bestG * scale);
    bestB = MAX(0.08, bestB * scale);

    return [UIColor colorWithRed:bestR green:bestG blue:bestB alpha:1.0];
}

static UIImage *YTMSliderTrackImage(UIColor *color) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(4, 3), NO, 0);
    [color setFill];
    UIBezierPath *p = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 4, 3) cornerRadius:1.5];
    [p fill];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(0, 1.5, 0, 1.5)];
}

static UIImage *YTMSliderThumbImage(CGFloat diameter) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), NO, 0);
    [[UIColor whiteColor] setFill];
    UIBezierPath *p = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, diameter, diameter)];
    [p fill];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

@interface YTMNowPlayingViewController () <UITableViewDataSource, UITableViewDelegate, UIActionSheetDelegate>
@end

@implementation YTMNowPlayingViewController {
    CAGradientLayer *_bgGradient;
    UIColor *_topTintColor;

    // Шапка
    UIView *_topBar;
    YTTappableView *_closeBtn;
    UIImageView *_closeIcon;
    UIView *_modePill;
    YTTappableView *_songTabBtn;
    UIImageView *_songTabIcon;
    YTTappableView *_videoTabBtn;
    UIImageView *_videoTabIcon;
    YTTappableView *_moreBtn;
    UIImageView *_moreIcon;

    // Центральная обложка / видео
    UIView *_artShadowBox;
    YTRoundedImageView *_artworkView;
    AVPlayerLayer *_videoLayer;
    NSString *_lastArtUrl;
    UIPanGestureRecognizer *_artPan;
    CGFloat _artPanStartX;
    UIView *_nextArtShadowBox;
    YTRoundedImageView *_nextArtworkView;

    // Инфо слева
    YTTappableView *_titleRow;
    UILabel *_titleLabel;
    UIImageView *_titleChevron;
    UILabel *_artistLabel;

    // Горизонтальная лента капсул-действий (Лайк/Дизлайк | Сохранить | Поделиться)
    UIScrollView *_pillsScroll;
    UIView *_ratingPill;
    YTTappableView *_likeTap;
    UIImageView *_likeIcon;
    UILabel *_ratingCountLabel;
    UIView *_ratingDivider;
    YTTappableView *_dislikeTap;
    UIImageView *_dislikeIcon;

    YTTappableView *_savePill;
    UIImageView *_saveIcon;
    UILabel *_saveLabel;

    YTTappableView *_sharePill;
    UIImageView *_shareIcon;
    UILabel *_shareLabel;

    // Полоса времени
    UISlider *_slider;
    BOOL _scrubbing;
    UILabel *_elapsedLabel;
    UILabel *_durationLabel;

    // Транспорт
    YTTappableView *_shuffleBtn;
    UIImageView *_shuffleIcon;
    UIView *_shuffleDot;
    YTTappableView *_prevBtn;
    UIImageView *_prevIcon;
    YTTappableView *_playBtn;
    UIImageView *_playIcon;
    YTLoadingRing *_spinner;
    YTTappableView *_nextBtn;
    UIImageView *_nextIcon;
    YTTappableView *_repeatBtn;
    UIImageView *_repeatIcon;
    UIView *_repeatDot;

    // Нижняя шторка: ДАЛЕЕ | ТЕКСТ | ПОХОЖИЕ
    UIView *_drawerView;
    YTTappableView *_drawerGripTap;
    UIView *_drawerGripBar;
    UILabel *_drawerClosedTitle;
    UIView *_drawerTabsBar;
    NSArray *_drawerTabButtons;
    UIView *_drawerIndicator;
    UITableView *_queueTable;
    UIScrollView *_lyricsScroll;
    UILabel *_lyricsLabel;
    UILabel *_lyricsFooterLabel;
    UITableView *_relatedTable;
    YTLoadingRing *_drawerSpinner;
    UILabel *_drawerEmptyLabel;

    BOOL _drawerOpen;
    NSInteger _drawerTab;
}

+ (void)presentFrom:(UIViewController *)host {
    if (host == nil || ![[YTMAudioEngine shared] hasActiveTrack]) {
        return;
    }
    YTMNowPlayingViewController *vc = [[YTMNowPlayingViewController alloc] init];
    [host presentViewController:vc animated:YES completion:nil];
}

- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation {
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        return YES;
    }
    return orientation == UIInterfaceOrientationPortrait;
}

- (void)loadView {
    YTUseFullScreenLayout(self);
    [super loadView];

    UIView *root = [self view];
    [root setBackgroundColor:YTColor(0x030303)];

    _topTintColor = YTColor(0x182334);
    _bgGradient = [CAGradientLayer layer];
    [_bgGradient setColors:@[
        (id)[_topTintColor CGColor],
        (id)[YTColor(0x0D131D) CGColor],
        (id)[YTColor(0x06080D) CGColor]
    ]];
    [_bgGradient setLocations:@[@0.0, @0.62, @1.0]];
    [[root layer] insertSublayer:_bgGradient atIndex:0];

    [self buildTopBar];
    [self buildMainControls];
    [self buildDrawer];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refreshState)
                                                 name:YTMAudioStateChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refreshProgress)
                                                 name:YTMAudioProgressNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refreshQueue)
                                                 name:YTMAudioQueueChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refreshExtras)
                                                 name:YTMAudioExtrasChangedNotification
                                               object:nil];

    [self refreshState];
    [self refreshProgress];
    [self refreshQueue];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildTopBar {
    _topBar = [[UIView alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_topBar];

    _closeBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_closeBtn setHighlights:YES];
    _closeIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_closeIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_closeIcon setImage:YTTintedImage(YTImage(@"ytm_chevron_down"), [UIColor whiteColor])];
    [_closeIcon setUserInteractionEnabled:NO];
    [_closeBtn addSubview:_closeIcon];
    [_topBar addSubview:_closeBtn];

    __weak YTMNowPlayingViewController *weakSelf = self;
    [_closeBtn setOnTap:^{
        [weakSelf dismissViewControllerAnimated:YES completion:nil];
    }];

    // Переключатель Аудио / Видео иконками как в современном YouTube Music
    _modePill = [[UIView alloc] initWithFrame:CGRectZero];
    [_modePill setBackgroundColor:YTColor(0x1EFFFFFF)];
    [[_modePill layer] setCornerRadius:17];
    [_topBar addSubview:_modePill];

    _songTabBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [[_songTabBtn layer] setCornerRadius:15];
    _songTabIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_songTabIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_songTabIcon setUserInteractionEnabled:NO];
    [_songTabBtn addSubview:_songTabIcon];
    [_modePill addSubview:_songTabBtn];

    _videoTabBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [[_videoTabBtn layer] setCornerRadius:15];
    [_videoTabBtn setUserInteractionEnabled:NO];
    _videoTabIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_videoTabIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_videoTabIcon setUserInteractionEnabled:NO];
    [_videoTabBtn addSubview:_videoTabIcon];
    [_modePill addSubview:_videoTabBtn];

    [_songTabBtn setOnTap:^{ [[YTMAudioEngine shared] setVideoMode:NO]; }];

    _moreBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_moreBtn setHighlights:YES];
    _moreIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_moreIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_moreIcon setImage:YTTintedImage(YTImage(@"ytm_more"), [UIColor whiteColor])];
    [_moreIcon setUserInteractionEnabled:NO];
    [_moreBtn addSubview:_moreIcon];
    [_topBar addSubview:_moreBtn];
    [_moreBtn setOnTap:^{
        [weakSelf showMoreMenu];
    }];
}

- (void)buildMainControls {
    __weak YTMNowPlayingViewController *weakSelf = self;

    _artShadowBox = [[UIView alloc] initWithFrame:CGRectZero];
    [[_artShadowBox layer] setShadowColor:[[UIColor blackColor] CGColor]];
    [[_artShadowBox layer] setShadowOpacity:0.45];
    [[_artShadowBox layer] setShadowRadius:16];
    [[_artShadowBox layer] setShadowOffset:CGSizeMake(0, 8)];
    [[self view] addSubview:_artShadowBox];

    _artworkView = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_artworkView setCornerRadius:10];
    [_artworkView setPlaceholderColor:YTColor(0x1EFFFFFF)];
    [_artShadowBox addSubview:_artworkView];

    _nextArtShadowBox = [[UIView alloc] initWithFrame:CGRectZero];
    [[_nextArtShadowBox layer] setShadowColor:[[UIColor blackColor] CGColor]];
    [[_nextArtShadowBox layer] setShadowOpacity:0.45];
    [[_nextArtShadowBox layer] setShadowRadius:16];
    [[_nextArtShadowBox layer] setShadowOffset:CGSizeMake(0, 8)];
    [_nextArtShadowBox setHidden:YES];
    [[self view] addSubview:_nextArtShadowBox];

    _nextArtworkView = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_nextArtworkView setCornerRadius:10];
    [_nextArtworkView setPlaceholderColor:YTColor(0x1EFFFFFF)];
    [_nextArtShadowBox addSubview:_nextArtworkView];

    _artPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleArtPan:)];
    [_artShadowBox addGestureRecognizer:_artPan];
    [_artShadowBox setUserInteractionEnabled:YES];

    _titleRow = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_titleRow setHighlights:NO];
    [_titleRow setOnTap:^{
        [weakSelf selectDrawerTab:0];
    }];
    [[self view] addSubview:_titleRow];

    _titleLabel = YTLabel(YTMFontDisplayBold(22), [UIColor whiteColor], 1);
    [_titleRow addSubview:_titleLabel];

    _titleChevron = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_titleChevron setContentMode:UIViewContentModeScaleAspectFit];
    [_titleChevron setImage:YTTintedImage(YTImage(@"ytm_chevron_right"), [UIColor whiteColor])];
    [_titleChevron setUserInteractionEnabled:NO];
    [_titleRow addSubview:_titleChevron];

    _artistLabel = YTLabel(YTFontRegular(15), YTColor(0xC2C9D6), 1);
    [[self view] addSubview:_artistLabel];

    // Горизонтальная полоса капсул-действий
    _pillsScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_pillsScroll setShowsHorizontalScrollIndicator:NO];
    [_pillsScroll setShowsVerticalScrollIndicator:NO];
    [[self view] addSubview:_pillsScroll];

    // Капсула 1: Лайк + счётчики | Дизлайк
    _ratingPill = [[UIView alloc] initWithFrame:CGRectZero];
    [_ratingPill setBackgroundColor:YTColor(0x18FFFFFF)];
    [[_ratingPill layer] setCornerRadius:18];
    [_ratingPill setClipsToBounds:NO];
    [_pillsScroll setClipsToBounds:NO];
    [_pillsScroll addSubview:_ratingPill];

    _likeTap = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_likeTap setHighlights:YES];
    [_likeTap setClipsToBounds:NO];
    [_likeTap setOnTap:^{
        BOOL willLike = ![[YTMAudioEngine shared].rating isEqualToString:@"like"];
        [[YTMAudioEngine shared] rateCurrent:@"like"];
        [weakSelf animateThumbButton:YES active:willLike];
    }];
    [_ratingPill addSubview:_likeTap];

    _likeIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_likeIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_likeIcon setUserInteractionEnabled:NO];
    [_likeTap addSubview:_likeIcon];

    _ratingCountLabel = YTLabel(YTFontMedium(13), [UIColor whiteColor], 1);
    [_likeTap addSubview:_ratingCountLabel];

    _ratingDivider = [[UIView alloc] initWithFrame:CGRectZero];
    [_ratingDivider setBackgroundColor:YTColor(0x28FFFFFF)];
    [_ratingPill addSubview:_ratingDivider];

    _dislikeTap = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_dislikeTap setHighlights:YES];
    [_dislikeTap setClipsToBounds:NO];
    [_dislikeTap setOnTap:^{
        BOOL willDislike = ![[YTMAudioEngine shared].rating isEqualToString:@"dislike"];
        [[YTMAudioEngine shared] rateCurrent:@"dislike"];
        [weakSelf animateThumbButton:NO active:willDislike];
    }];
    [_ratingPill addSubview:_dislikeTap];

    _dislikeIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_dislikeIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_dislikeIcon setUserInteractionEnabled:NO];
    [_dislikeTap addSubview:_dislikeIcon];

    // Капсула 2: Сохранить (Открыть очередь/Текст или добавить в плейлист)
    _savePill = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_savePill setBackgroundColor:YTColor(0x18FFFFFF)];
    [[_savePill layer] setCornerRadius:18];
    [_savePill setHighlights:YES];
    [_savePill setOnTap:^{ [weakSelf selectDrawerTab:0]; }];
    [_pillsScroll addSubview:_savePill];

    _saveIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_saveIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_saveIcon setImage:YTTintedImage(YTImage(@"ytm_list_add"), [UIColor whiteColor])];
    [_saveIcon setUserInteractionEnabled:NO];
    [_savePill addSubview:_saveIcon];

    _saveLabel = YTLabel(YTFontMedium(13), [UIColor whiteColor], 1);
    [_saveLabel setText:@"Очередь"];
    [_savePill addSubview:_saveLabel];

    // Капсула 3: Поделиться
    _sharePill = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_sharePill setBackgroundColor:YTColor(0x18FFFFFF)];
    [[_sharePill layer] setCornerRadius:18];
    [_sharePill setHighlights:YES];
    [_sharePill setOnTap:^{ [weakSelf shareCurrentTrack]; }];
    [_pillsScroll addSubview:_sharePill];

    _shareIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_shareIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_shareIcon setImage:YTTintedImage(YTImage(@"ytm_share"), [UIColor whiteColor])];
    [_shareIcon setUserInteractionEnabled:NO];
    [_sharePill addSubview:_shareIcon];

    _shareLabel = YTLabel(YTFontMedium(13), [UIColor whiteColor], 1);
    [_shareLabel setText:@"Поделиться"];
    [_sharePill addSubview:_shareLabel];

    // Скраббер
    _slider = [[UISlider alloc] initWithFrame:CGRectZero];
    [_slider setMinimumTrackImage:YTMSliderTrackImage([UIColor whiteColor])
                         forState:UIControlStateNormal];
    [_slider setMaximumTrackImage:YTMSliderTrackImage(YTColor(0x38FFFFFF))
                         forState:UIControlStateNormal];
    [_slider setThumbImage:YTMSliderThumbImage(12) forState:UIControlStateNormal];
    [_slider setThumbImage:YTMSliderThumbImage(16) forState:UIControlStateHighlighted];
    [_slider addTarget:self action:@selector(scrubBegin) forControlEvents:UIControlEventTouchDown];
    [_slider addTarget:self action:@selector(scrubChanged) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(scrubEnd)
      forControlEvents:(UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel)];
    [[self view] addSubview:_slider];

    _elapsedLabel = YTLabel(YTFontRegular(12), YTColor(0xBBFFFFFF), 1);
    [_elapsedLabel setText:@"0:00"];
    [[self view] addSubview:_elapsedLabel];

    _durationLabel = YTLabel(YTFontRegular(12), YTColor(0xBBFFFFFF), 1);
    [_durationLabel setText:@"0:00"];
    [_durationLabel setTextAlignment:NSTextAlignmentRight];
    [[self view] addSubview:_durationLabel];

    // Транспорт
    _shuffleBtn = [self makeIconBtn:&(_shuffleIcon) action:^{ [[YTMAudioEngine shared] toggleShuffle]; }];
    _shuffleDot = [[UIView alloc] initWithFrame:CGRectZero];
    [_shuffleDot setBackgroundColor:[UIColor whiteColor]];
    [[_shuffleDot layer] setCornerRadius:2];
    [_shuffleDot setUserInteractionEnabled:NO];
    [_shuffleBtn addSubview:_shuffleDot];

    _prevBtn    = [self makeIconBtn:&(_prevIcon)    action:^{ [[YTMAudioEngine shared] playPrevious]; }];
    _nextBtn    = [self makeIconBtn:&(_nextIcon)    action:^{ [[YTMAudioEngine shared] playNext]; }];
    _repeatBtn  = [self makeIconBtn:&(_repeatIcon)  action:^{ [[YTMAudioEngine shared] cycleRepeatMode]; }];
    _repeatDot = [[UIView alloc] initWithFrame:CGRectZero];
    [_repeatDot setBackgroundColor:[UIColor whiteColor]];
    [[_repeatDot layer] setCornerRadius:2];
    [_repeatDot setUserInteractionEnabled:NO];
    [_repeatBtn addSubview:_repeatDot];

    _playBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_playBtn setBackgroundColor:[UIColor whiteColor]];
    [[_playBtn layer] setCornerRadius:34];
    [_playBtn setOnTap:^{ [[YTMAudioEngine shared] togglePlayPause]; }];

    _playIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_playIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_playIcon setUserInteractionEnabled:NO];
    [_playBtn addSubview:_playIcon];

    _spinner = [[YTLoadingRing alloc] initWithFrame:CGRectZero];
    [_spinner setHidden:YES];
    [_playBtn addSubview:_spinner];
    [[self view] addSubview:_playBtn];
}

- (YTTappableView *)makeIconBtn:(UIImageView *__strong *)iconOut action:(dispatch_block_t)action {
    YTTappableView *btn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [btn setHighlights:YES];
    UIImageView *iv = [[UIImageView alloc] initWithFrame:CGRectZero];
    [iv setContentMode:UIViewContentModeScaleAspectFit];
    [iv setUserInteractionEnabled:NO];
    [btn addSubview:iv];
    [btn setOnTap:action];
    [[self view] addSubview:btn];
    if (iconOut != NULL) {
        *iconOut = iv;
    }
    return btn;
}

- (void)buildDrawer {
    _drawerView = [[UIView alloc] initWithFrame:CGRectZero];
    [_drawerView setBackgroundColor:YTColor(0xEE101319)];
    [[_drawerView layer] setCornerRadius:16];
    [[self view] addSubview:_drawerView];

    __weak YTMNowPlayingViewController *weakSelf = self;

    _drawerGripTap = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_drawerGripTap setHighlights:NO];
    [_drawerGripTap setOnTap:^{
        [weakSelf setDrawerOpen:!weakSelf.drawerIsOpen];
    }];
    [_drawerView addSubview:_drawerGripTap];

    _drawerGripBar = [[UIView alloc] initWithFrame:CGRectZero];
    [_drawerGripBar setBackgroundColor:YTColor(0x48FFFFFF)];
    [[_drawerGripBar layer] setCornerRadius:2];
    [_drawerGripBar setUserInteractionEnabled:NO];
    [_drawerGripTap addSubview:_drawerGripBar];

    _drawerClosedTitle = YTLabel(YTFontMedium(14), YTColor(0xDCE2EC), 1);
    [_drawerClosedTitle setTextAlignment:NSTextAlignmentCenter];
    [_drawerClosedTitle setText:@"Далее"];
    [_drawerGripTap addSubview:_drawerClosedTitle];

    _drawerTabsBar = [[UIView alloc] initWithFrame:CGRectZero];
    [_drawerTabsBar setHidden:YES];
    [_drawerView addSubview:_drawerTabsBar];

    NSArray *titles = @[@"ДАЛЕЕ", @"ТЕКСТ", @"ПОХОЖИЕ"];
    NSMutableArray *btns = [NSMutableArray array];

    for (NSUInteger i = 0; i < [titles count]; i++) {
        YTTappableView *tb = [[YTTappableView alloc] initWithFrame:CGRectZero];
        UILabel *lbl = YTLabel(YTFontSemiBold(13), YTColor(0x99FFFFFF), 1);
        [lbl setTag:101];
        [lbl setText:[titles objectAtIndex:i]];
        [lbl setTextAlignment:NSTextAlignmentCenter];
        [tb addSubview:lbl];

        if (i == 1 || i == 2) {
            [tb setUserInteractionEnabled:NO];
            [lbl setTextColor:YTColor(0x3DFFFFFF)];
        } else {
            NSInteger idx = (NSInteger)i;
            [tb setOnTap:^{
                [weakSelf selectDrawerTab:idx];
            }];
        }

        [_drawerTabsBar addSubview:tb];
        [btns addObject:tb];
    }
    _drawerTabButtons = btns;

    _drawerIndicator = [[UIView alloc] initWithFrame:CGRectZero];
    [_drawerIndicator setBackgroundColor:[UIColor whiteColor]];
    [_drawerTabsBar addSubview:_drawerIndicator];

    _queueTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    [_queueTable setDataSource:self];
    [_queueTable setDelegate:self];
    [_queueTable setSeparatorStyle:UITableViewCellSeparatorStyleNone];
    [_queueTable setBackgroundColor:[UIColor clearColor]];
    [_queueTable setBackgroundView:nil];
    [_queueTable setHidden:YES];
    [_drawerView addSubview:_queueTable];

    _lyricsScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_lyricsScroll setHidden:YES];
    _lyricsLabel = YTLabel(YTFontMedium(17), [UIColor whiteColor], 0);
    [_lyricsScroll addSubview:_lyricsLabel];
    _lyricsFooterLabel = YTLabel(YTFontRegular(12), YTColor(0x88FFFFFF), 2);
    [_lyricsScroll addSubview:_lyricsFooterLabel];
    [_drawerView addSubview:_lyricsScroll];

    _relatedTable = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    [_relatedTable setDataSource:self];
    [_relatedTable setDelegate:self];
    [_relatedTable setSeparatorStyle:UITableViewCellSeparatorStyleNone];
    [_relatedTable setBackgroundColor:[UIColor clearColor]];
    [_relatedTable setBackgroundView:nil];
    [_relatedTable setHidden:YES];
    [_drawerView addSubview:_relatedTable];

    _drawerSpinner = [[YTLoadingRing alloc] initWithFrame:CGRectZero];
    [_drawerSpinner setHidden:YES];
    [_drawerView addSubview:_drawerSpinner];

    _drawerEmptyLabel = YTLabel(YTFontRegular(14), YTColor(0x99FFFFFF), 2);
    [_drawerEmptyLabel setTextAlignment:NSTextAlignmentCenter];
    [_drawerEmptyLabel setHidden:YES];
    [_drawerView addSubview:_drawerEmptyLabel];
}

- (BOOL)drawerIsOpen {
    return _drawerOpen;
}

#pragma mark Логика шторки

- (void)selectDrawerTab:(NSInteger)tab {
    if (tab == 1 || tab == 2) {
        return;
    }
    if (_drawerOpen && _drawerTab == tab) {
        [self setDrawerOpen:NO];
        return;
    }

    _drawerTab = tab;
    [self setDrawerOpen:YES];
    [self updateDrawerContents];
}

- (void)setDrawerOpen:(BOOL)open {
    _drawerOpen = open;
    [_drawerClosedTitle setHidden:open];
    [_drawerTabsBar setHidden:!open];

    [UIView animateWithDuration:0.25 animations:^{
        [self layoutDrawerFrame];
    }];
    if (open) {
        [self updateDrawerContents];
    } else {
        [_queueTable setHidden:YES];
        [_lyricsScroll setHidden:YES];
        [_relatedTable setHidden:YES];
        [_drawerSpinner setHidden:YES];
        [_drawerEmptyLabel setHidden:YES];
    }
    [self updateDrawerTabsAppearance];
}

- (void)updateDrawerTabsAppearance {
    for (NSUInteger i = 0; i < [_drawerTabButtons count]; i++) {
        YTTappableView *tb = [_drawerTabButtons objectAtIndex:i];
        UILabel *lbl = (UILabel *)[tb viewWithTag:101];
        if (i == 1 || i == 2) {
            [lbl setTextColor:YTColor(0x3DFFFFFF)];
            continue;
        }
        BOOL active = (_drawerOpen && (NSInteger)i == _drawerTab);
        [lbl setTextColor:active ? [UIColor whiteColor] : YTColor(0x99FFFFFF)];
    }
    [_drawerIndicator setHidden:!_drawerOpen];
    if (_drawerOpen && _drawerTab >= 0 && _drawerTab < (NSInteger)[_drawerTabButtons count]) {
        CGRect bf = [[_drawerTabButtons objectAtIndex:(NSUInteger)_drawerTab] frame];
        [_drawerIndicator setFrame:CGRectMake(bf.origin.x + 14, bf.size.height - 2,
                                              MAX(10, bf.size.width - 28), 2)];
    }
}

- (void)updateDrawerContents {
    if (!_drawerOpen) {
        return;
    }
    YTMAudioEngine *eng = [YTMAudioEngine shared];
    [_queueTable setHidden:(_drawerTab != 0)];
    [_lyricsScroll setHidden:(_drawerTab != 1)];
    [_relatedTable setHidden:(_drawerTab != 2)];
    [_drawerEmptyLabel setHidden:YES];
    [_drawerSpinner stop];
    [_drawerSpinner setHidden:YES];

    if (_drawerTab == 0) {
        [_queueTable reloadData];
    } else if (_drawerTab == 1) {
        [eng loadLyricsIfNeeded];
        if (eng.lyricsLoading) {
            [_drawerSpinner setHidden:NO];
            [_drawerSpinner start];
        } else if ([eng.lyricsText length] > 0) {
            [_lyricsLabel setText:eng.lyricsText];
            [_lyricsFooterLabel setText:(eng.lyricsFooter ?: @"")];
            [self layoutLyrics];
        } else {
            [_lyricsLabel setText:@""];
            [_lyricsFooterLabel setText:@""];
            [_drawerEmptyLabel setText:@"Текст для этого трека недоступен"];
            [_drawerEmptyLabel setHidden:NO];
        }
    } else if (_drawerTab == 2) {
        [eng loadRelatedIfNeeded];
        if (eng.relatedLoading) {
            [_drawerSpinner setHidden:NO];
            [_drawerSpinner start];
        } else if ([eng.relatedPage.shelves count] > 0) {
            [_relatedTable reloadData];
        } else {
            [_drawerEmptyLabel setText:@"Похожие треки не найдены"];
            [_drawerEmptyLabel setHidden:NO];
        }
    }
}

#pragma mark Состояние

- (void)refreshState {
    YTMAudioEngine *eng = [YTMAudioEngine shared];
    YTMItem *item = [eng currentItem];
    if (item == nil) {
        return;
    }

    [_titleLabel setText:(item.title ?: @"")];
    NSString *artist = [item.artistName length] > 0 ? item.artistName : [item displaySubtitle];
    [_artistLabel setText:(artist ?: @"")];

    if ([eng.queueTitle length] > 0) {
        [_drawerClosedTitle setText:eng.queueTitle];
    } else {
        [_drawerClosedTitle setText:@"Далее"];
    }

    if (![_lastArtUrl isEqualToString:item.thumbnail]) {
        _lastArtUrl = [item.thumbnail copy];
        [YTImageLoader loadInto:_artworkView url:item.thumbnail targetWidth:544];

        NSString *wanted = [item.thumbnail copy];
        __weak YTMNowPlayingViewController *weakSelf = self;
        [YTImageLoader loadUrl:item.thumbnail targetWidth:120 completion:^(UIImage *image) {
            if (![[YTMAudioEngine shared].currentItem.thumbnail isEqualToString:wanted]) {
                return;
            }
            [weakSelf applyArtworkTint:YTMDominantDarkColor(image)];
        }];
    }

    // Режим Трек / Видео иконками (Видео временно не кликабельно)
    [_songTabBtn setBackgroundColor:YTColor(0x2EFFFFFF)];
    [_videoTabBtn setBackgroundColor:[UIColor clearColor]];
    [_songTabIcon setImage:YTTintedImage(
        YTImage(@"ytm_headset"),
        [UIColor whiteColor])];
    [_videoTabIcon setImage:YTTintedImage(
        YTImage(@"ytm_video"),
        YTColor(0x38FFFFFF))];

    if (eng.videoMode && eng.player != nil) {
        if (_videoLayer == nil) {
            _videoLayer = [AVPlayerLayer playerLayerWithPlayer:eng.player];
            [_videoLayer setVideoGravity:AVLayerVideoGravityResizeAspect];
            [_videoLayer setCornerRadius:10];
            [_videoLayer setMasksToBounds:YES];
            [_videoLayer setBackgroundColor:[[UIColor blackColor] CGColor]];
            [[_artShadowBox layer] addSublayer:_videoLayer];
        } else if ([_videoLayer player] != eng.player) {
            [_videoLayer setPlayer:eng.player];
        }
        [_videoLayer setHidden:NO];
        [_videoLayer setFrame:[_artworkView bounds]];
    } else {
        [_videoLayer setHidden:YES];
    }

    // Капсула лайков и дизлайков со счётчиками
    BOOL liked = [eng.rating isEqualToString:@"like"];
    BOOL disliked = [eng.rating isEqualToString:@"dislike"];

    [_likeIcon setImage:YTTintedImage(
        YTImage(liked ? @"ytm_like_on" : @"ytm_like"),
        [UIColor whiteColor])];
    [_dislikeIcon setImage:YTTintedImage(
        YTImage(disliked ? @"ytm_dislike_on" : @"ytm_dislike"),
        [UIColor whiteColor])];

    NSString *countStr = nil;
    if ([eng.likeCountText length] > 0 && [eng.dislikeCountText length] > 0) {
        countStr = [NSString stringWithFormat:@"%@ • %@", eng.likeCountText, eng.dislikeCountText];
    } else if ([eng.likeCountText length] > 0) {
        countStr = eng.likeCountText;
    } else if (liked) {
        countStr = @"Нравится";
    }
    [_ratingCountLabel setText:(countStr ?: @"")];
    [_ratingPill setBackgroundColor:(liked || disliked) ? YTColor(0x2AFFFFFF) : YTColor(0x18FFFFFF)];

    // Транспорт
    [_shuffleIcon setImage:YTTintedImage(
        YTImage(eng.shuffleEnabled ? @"ytm_shuffle_on" : @"ytm_shuffle"),
        eng.shuffleEnabled ? [UIColor whiteColor] : YTColor(0x66FFFFFF))];
    [_shuffleDot setHidden:!eng.shuffleEnabled];

    [_prevIcon setImage:YTTintedImage(YTImage(@"ytm_prev"), [UIColor whiteColor])];
    [_nextIcon setImage:YTTintedImage(YTImage(@"ytm_next"), [UIColor whiteColor])];

    NSString *repName = @"ytm_repeat";
    if (eng.repeatMode == YTMRepeatAll) { repName = @"ytm_repeat_on"; }
    else if (eng.repeatMode == YTMRepeatOne) { repName = @"ytm_repeat_one"; }
    BOOL repOn = (eng.repeatMode != YTMRepeatOff);
    [_repeatIcon setImage:YTTintedImage(
        YTImage(repName),
        repOn ? [UIColor whiteColor] : YTColor(0x66FFFFFF))];
    [_repeatDot setHidden:!repOn];

    if (eng.isLoading) {
        [_playIcon setHidden:YES];
        [_spinner setHidden:NO];
        [_spinner start];
    } else {
        [_spinner stop];
        [_spinner setHidden:YES];
        [_playIcon setHidden:NO];
        NSString *pName = eng.isPlaying ? @"ytm_pause" : @"ytm_play";
        [_playIcon setImage:YTTintedImage(YTImage(pName), [UIColor blackColor])];
    }

    if ([eng.errorMessage length] > 0) {
        [_artistLabel setText:eng.errorMessage];
    }

    [[self view] setNeedsLayout];
}

- (void)applyArtworkTint:(UIColor *)color {
    _topTintColor = color ?: YTColor(0x182334);
    [_bgGradient setColors:@[
        (id)[_topTintColor CGColor],
        (id)[YTColor(0x0D131D) CGColor],
        (id)[YTColor(0x06080D) CGColor]
    ]];
}

- (void)refreshProgress {
    if (_scrubbing) {
        return;
    }
    YTMAudioEngine *eng = [YTMAudioEngine shared];
    [_elapsedLabel setText:YTMFormatTime(eng.currentTime)];
    [_durationLabel setText:YTMFormatTime(eng.duration)];
    if (eng.duration > 0) {
        [_slider setValue:(float)MIN(1.0, MAX(0.0, eng.currentTime / eng.duration))];
    } else {
        [_slider setValue:0];
    }
}

- (void)refreshQueue {
    [_queueTable reloadData];
}

- (void)refreshExtras {
    if (_drawerOpen) {
        [self updateDrawerContents];
    }
}

#pragma mark Скраббер, шаринг и меню

- (void)scrubBegin {
    _scrubbing = YES;
}

- (void)scrubChanged {
    NSTimeInterval d = [YTMAudioEngine shared].duration;
    if (d > 0) {
        [_elapsedLabel setText:YTMFormatTime([_slider value] * d)];
    }
}

- (void)scrubEnd {
    _scrubbing = NO;
    NSTimeInterval d = [YTMAudioEngine shared].duration;
    if (d > 0) {
        [[YTMAudioEngine shared] seekTo:[_slider value] * d];
    }
}

- (void)shareCurrentTrack {
    YTMItem *cur = [YTMAudioEngine shared].currentItem;
    if ([cur.videoId length] == 0) {
        return;
    }
    NSString *link = [NSString stringWithFormat:@"https://music.youtube.com/watch?v=%@", cur.videoId];
    Class activityClass = NSClassFromString(@"UIActivityViewController");
    if (activityClass != nil) {
        NSURL *url = [NSURL URLWithString:link];
        UIViewController *sheet = [[activityClass alloc] initWithActivityItems:@[url]
                                                         applicationActivities:nil];
        [self presentViewController:sheet animated:YES completion:nil];
    } else {
        [[UIPasteboard generalPasteboard] setString:link];
    }
}

- (void)showMoreMenu {
    YTMItem *cur = [YTMAudioEngine shared].currentItem;
    if (cur == nil) {
        return;
    }
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:cur.title
                                                       delegate:self
                                              cancelButtonTitle:@"Отмена"
                                         destructiveButtonTitle:nil
                                              otherButtonTitles:@"Скопировать ссылку",
                                                                @"Остановить плеер",
                                                                nil];
    [sheet showInView:[self view]];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    YTMItem *cur = [YTMAudioEngine shared].currentItem;
    if (buttonIndex == 0 && [cur.videoId length] > 0) {
        NSString *link = [NSString stringWithFormat:@"https://music.youtube.com/watch?v=%@", cur.videoId];
        [[UIPasteboard generalPasteboard] setString:link];
    } else if (buttonIndex == 1) {
        [[YTMAudioEngine shared] stop];
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

#pragma mark Анимация лайка (like_tap_feedback)

- (void)animateThumbButton:(BOOL)isLike active:(BOOL)active {
    UIImageView *icon = isLike ? _likeIcon : _dislikeIcon;
    UIView *host = isLike ? _likeTap : _dislikeTap;
    if (icon == nil || host == nil) {
        return;
    }

    [[icon layer] removeAllAnimations];

    if (!active) {
        CAKeyframeAnimation *popOff = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        [popOff setValues:@[@1.0, @0.84, @1.0]];
        [popOff setDuration:0.22];
        [[icon layer] addAnimation:popOff forKey:@"thumbOff"];
        return;
    }

    // Ключевые кадры из оригинального like_tap_feedback.json (масштаб + покачивание)
    CAKeyframeAnimation *scale = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    [scale setValues:@[@0.5, @1.32, @0.92, @1.0]];
    [scale setKeyTimes:@[@0.0, @0.32, @0.68, @1.0]];
    [scale setDuration:0.48];
    [[icon layer] addAnimation:scale forKey:@"thumbScale"];

    CGFloat dir = isLike ? 1.0 : -1.0;
    CAKeyframeAnimation *rot = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    [rot setValues:@[
        @(0.226 * dir),   // +13°
        @(-0.192 * dir),  // -11°
        @(0.122 * dir),   // +7°
        @(0.0)
    ]];
    [rot setKeyTimes:@[@0.0, @0.34, @0.68, @1.0]];
    [rot setDuration:0.50];
    [[icon layer] addAnimation:rot forKey:@"thumbRot"];

    // 5 радиальных лучей вспышки под углом 72° (как Shape Layer 8..19 в like_tap_feedback.json)
    if (isLike) {
        CGPoint center = [icon center];
        for (int i = 0; i < 5; i++) {
            double deg = -90.0 + i * 72.0;
            double rad = deg * M_PI / 180.0;
            double cs = cos(rad);
            double sn = sin(rad);

            UIBezierPath *rayPath = [UIBezierPath bezierPath];
            [rayPath moveToPoint:CGPointMake(center.x + cs * 10.0, center.y + sn * 10.0)];
            [rayPath addLineToPoint:CGPointMake(center.x + cs * 21.0, center.y + sn * 21.0)];

            CAShapeLayer *ray = [CAShapeLayer layer];
            [ray setPath:[rayPath CGPath]];
            [ray setStrokeColor:[[UIColor whiteColor] CGColor]];
            [ray setLineWidth:2.0];
            [ray setLineCap:kCALineCapRound];
            [ray setFillColor:[[UIColor clearColor] CGColor]];
            [[host layer] addSublayer:ray];

            CABasicAnimation *endAnim = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
            [endAnim setFromValue:@0.0];
            [endAnim setToValue:@1.0];

            CABasicAnimation *startAnim = [CABasicAnimation animationWithKeyPath:@"strokeStart"];
            [startAnim setFromValue:@0.0];
            [startAnim setToValue:@1.0];
            [startAnim setBeginTime:0.12];

            CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
            [fade setFromValue:@1.0];
            [fade setToValue:@0.0];
            [fade setBeginTime:0.22];

            CAAnimationGroup *grp = [CAAnimationGroup animation];
            [grp setAnimations:@[endAnim, startAnim, fade]];
            [grp setDuration:0.44];
            [grp setFillMode:kCAFillModeForwards];
            [grp setRemovedOnCompletion:NO];
            [ray addAnimation:grp forKey:@"burst"];

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.48 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [ray removeFromSuperlayer];
            });
        }
    }
}

#pragma mark Таблицы шторки

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (tableView == _relatedTable) {
        return (NSInteger)[[YTMAudioEngine shared].relatedPage.shelves count];
    }
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (tableView == _queueTable) {
        return (NSInteger)[[YTMAudioEngine shared].queue count];
    }
    YTMShelf *s = [[YTMAudioEngine shared].relatedPage.shelves objectAtIndex:(NSUInteger)section];
    return (NSInteger)[s.items count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (tableView == _relatedTable) {
        YTMShelf *s = [[YTMAudioEngine shared].relatedPage.shelves objectAtIndex:(NSUInteger)section];
        return s.title;
    }
    return nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 62;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *reuse = @"YTMQueueRow";
    YTMTrackRowCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (cell == nil) {
        cell = [[YTMTrackRowCell alloc] initWithStyle:UITableViewCellStyleDefault
                                      reuseIdentifier:reuse];
    }

    if (tableView == _queueTable) {
        YTMAudioEngine *eng = [YTMAudioEngine shared];
        YTMItem *it = [eng.queue objectAtIndex:(NSUInteger)indexPath.row];
        [cell bind:it index:indexPath.row isCurrent:(indexPath.row == eng.currentIndex)];
    } else {
        YTMShelf *s = [[YTMAudioEngine shared].relatedPage.shelves objectAtIndex:(NSUInteger)indexPath.section];
        YTMItem *it = [s.items objectAtIndex:(NSUInteger)indexPath.row];
        [cell bind:it index:indexPath.row isCurrent:NO];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (tableView == _queueTable) {
        [[YTMAudioEngine shared] playAtIndex:indexPath.row];
    } else {
        YTMShelf *s = [[YTMAudioEngine shared].relatedPage.shelves objectAtIndex:(NSUInteger)indexPath.section];
        YTMItem *it = [s.items objectAtIndex:(NSUInteger)indexPath.row];
        if ([it isPlayable]) {
            [[YTMAudioEngine shared] playItem:it];
        }
    }
}

#pragma mark Раскладка

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutAll];
}

- (void)layoutLyrics {
    CGRect box = [_lyricsScroll bounds];
    CGFloat w = MAX(100, box.size.width - 40);
    CGFloat h = YTTextHeight([_lyricsLabel text], [_lyricsLabel font], w, 0);
    [_lyricsLabel setFrame:CGRectMake(20, 16, w, h)];

    CGFloat fh = YTTextHeight([_lyricsFooterLabel text], [_lyricsFooterLabel font], w, 2);
    [_lyricsFooterLabel setFrame:CGRectMake(20, 16 + h + 16, w, fh)];
    [_lyricsScroll setContentSize:CGSizeMake(box.size.width, 16 + h + 16 + fh + 28)];
}

- (void)layoutDrawerFrame {
    CGRect box = [[self view] bounds];
    CGFloat closedH = 56;
    CGFloat topY = _drawerOpen ? (YTStatusBarHeight() + 54) : (box.size.height - closedH);
    [_drawerView setFrame:CGRectMake(0, topY, box.size.width, box.size.height - topY)];

    CGRect db = [_drawerView bounds];
    [_drawerGripTap setFrame:CGRectMake(0, 0, db.size.width, _drawerOpen ? 26 : closedH)];
    [_drawerGripBar setFrame:CGRectMake(floor((db.size.width - 36) / 2.0), 8, 36, 4)];
    [_drawerClosedTitle setFrame:CGRectMake(20, 18, db.size.width - 40, 24)];

    CGFloat tabsTop = 24;
    [_drawerTabsBar setFrame:CGRectMake(0, tabsTop, db.size.width, 46)];
    CGFloat tw = floor(db.size.width / 3.0);
    for (NSUInteger i = 0; i < [_drawerTabButtons count]; i++) {
        YTTappableView *tb = [_drawerTabButtons objectAtIndex:i];
        [tb setFrame:CGRectMake(i * tw, 0, tw, 46)];
        UILabel *lbl = (UILabel *)[tb viewWithTag:101];
        [lbl setFrame:CGRectMake(0, 0, tw, 46)];
    }

    CGFloat bodyTop = tabsTop + 48;
    CGRect body = CGRectMake(0, bodyTop, db.size.width, MAX(0, db.size.height - bodyTop));
    [_queueTable setFrame:body];
    [_lyricsScroll setFrame:body];
    [_relatedTable setFrame:body];
    [_drawerSpinner setFrame:CGRectMake((db.size.width - 30) / 2.0,
                                        bodyTop + (body.size.height - 30) / 2.0, 30, 30)];
    [_drawerEmptyLabel setFrame:CGRectMake(24, bodyTop + (body.size.height - 44) / 2.0,
                                           db.size.width - 48, 44)];
    if (_drawerOpen && _drawerTab == 1) {
        [self layoutLyrics];
    }
    [self updateDrawerTabsAppearance];
}

- (void)layoutAll {
    CGRect box = [[self view] bounds];
    [_bgGradient setFrame:box];

    CGFloat topPad = YTStatusBarHeight();
    [_topBar setFrame:CGRectMake(0, topPad, box.size.width, 48)];

    [_closeBtn setFrame:CGRectMake(8, 2, 44, 44)];
    [_closeIcon setFrame:CGRectMake(10, 10, 24, 24)];

    [_moreBtn setFrame:CGRectMake(box.size.width - 52, 2, 44, 44)];
    [_moreIcon setFrame:CGRectMake(11, 11, 22, 22)];

    CGFloat pillW = 104;
    [_modePill setFrame:CGRectMake((box.size.width - pillW) / 2.0, 7, pillW, 34)];
    [_songTabBtn setFrame:CGRectMake(2, 2, 50, 30)];
    [_songTabIcon setFrame:CGRectMake(15, 5, 20, 20)];
    [_videoTabBtn setFrame:CGRectMake(52, 2, 50, 30)];
    [_videoTabIcon setFrame:CGRectMake(15, 5, 20, 20)];

    CGFloat padX = 24;
    CGFloat contentW = box.size.width - padX * 2;
    CGFloat bottomReserved = 76;
    CGFloat availH = box.size.height - (topPad + 48) - bottomReserved;

    CGFloat titleH = ceil([[_titleLabel font] lineHeight]);
    CGFloat controlsH = titleH + 22 + 10 + 36 + 10 + 40 + 68 + 8;
    CGFloat artSide = MIN(contentW, MAX(140, availH - controlsH - 12));
    CGFloat artX = floor((box.size.width - artSide) / 2.0);
    CGFloat artY = topPad + 48 + MAX(0, floor((availH - artSide - controlsH) / 2.0));

    [_artShadowBox setFrame:CGRectMake(artX, artY, artSide, artSide)];
    [_artworkView setFrame:CGRectMake(0, 0, artSide, artSide)];
    if (_videoLayer != nil) {
        [_videoLayer setFrame:CGRectMake(0, 0, artSide, artSide)];
    }

    // Название + > + исполнитель слева во всю ширину
    CGFloat y = artY + artSide + 14;
    [_titleRow setFrame:CGRectMake(padX, y, contentW, titleH)];
    CGSize tSize = [[_titleLabel text] sizeWithFont:[_titleLabel font]];
    CGFloat textW = MIN(contentW - 22, ceil(tSize.width));
    [_titleLabel setFrame:CGRectMake(0, 0, textW, titleH)];
    [_titleChevron setFrame:CGRectMake(textW + 4, floor((titleH - 16) / 2.0), 16, 16)];
    [_titleChevron setHidden:([[_titleLabel text] length] == 0)];

    [_artistLabel setFrame:CGRectMake(padX, y + titleH + 2, contentW, 20)];

    // Горизонтальная лента капсул: [👍 37K • 785 | 👎]  [≡+ Очередь]  [↪ Поделиться]
    CGFloat pillsY = y + titleH + 2 + 20 + 10;
    [_pillsScroll setFrame:CGRectMake(0, pillsY, box.size.width, 36)];

    CGFloat px = padX;
    NSString *cnt = [_ratingCountLabel text];
    CGFloat cntW = ([cnt length] > 0) ? ceil([cnt sizeWithFont:[_ratingCountLabel font]].width) + 6 : 0;
    CGFloat likeW = 14 + 20 + cntW + 10;
    CGFloat dislikeW = 42;
    CGFloat ratingW = likeW + 1 + dislikeW;

    [_ratingPill setFrame:CGRectMake(px, 0, ratingW, 36)];
    [_likeTap setFrame:CGRectMake(0, 0, likeW, 36)];
    [_likeIcon setFrame:CGRectMake(14, 8, 20, 20)];
    [_ratingCountLabel setFrame:CGRectMake(38, 0, cntW, 36)];
    [_ratingDivider setFrame:CGRectMake(likeW, 9, 1, 18)];
    [_dislikeTap setFrame:CGRectMake(likeW + 1, 0, dislikeW, 36)];
    [_dislikeIcon setFrame:CGRectMake(10, 8, 20, 20)];
    px += ratingW + 10;

    CGFloat saveTextW = ceil([[_saveLabel text] sizeWithFont:[_saveLabel font]].width);
    CGFloat saveW = 14 + 20 + 6 + saveTextW + 16;
    [_savePill setFrame:CGRectMake(px, 0, saveW, 36)];
    [_saveIcon setFrame:CGRectMake(14, 8, 20, 20)];
    [_saveLabel setFrame:CGRectMake(40, 0, saveTextW, 36)];
    px += saveW + 10;

    CGFloat shareTextW = ceil([[_shareLabel text] sizeWithFont:[_shareLabel font]].width);
    CGFloat shareW = 14 + 20 + 6 + shareTextW + 16;
    [_sharePill setFrame:CGRectMake(px, 0, shareW, 36)];
    [_shareIcon setFrame:CGRectMake(14, 8, 20, 20)];
    [_shareLabel setFrame:CGRectMake(40, 0, shareTextW, 36)];
    px += shareW + padX;

    [_pillsScroll setContentSize:CGSizeMake(MAX(px, box.size.width), 36)];

    // Скраббер
    CGFloat scrubY = pillsY + 36 + 10;
    [_slider setFrame:CGRectMake(padX, scrubY, contentW, 24)];
    [_elapsedLabel setFrame:CGRectMake(padX, scrubY + 22, 80, 16)];
    [_durationLabel setFrame:CGRectMake(box.size.width - padX - 80, scrubY + 22, 80, 16)];

    // Транспорт: Prev и Next ближе к Play/Pause, с запасом от Shuffle/Repeat и шторки
    CGFloat transY = scrubY + 40;
    CGFloat playSize = 68;
    [_playBtn setFrame:CGRectMake((box.size.width - playSize) / 2.0, transY, playSize, playSize)];
    [_playIcon setFrame:CGRectMake((playSize - 34) / 2.0, (playSize - 34) / 2.0, 34, 34)];
    [_spinner setFrame:CGRectMake((playSize - 28) / 2.0, (playSize - 28) / 2.0, 28, 28)];

    CGFloat smallBtn = 44;
    CGFloat smallY = transY + (playSize - smallBtn) / 2.0;
    CGFloat cx = box.size.width / 2.0;
    CGFloat innerGap = MIN(22, MAX(10, (contentW - playSize - smallBtn * 4) / 4.0));

    [_prevBtn setFrame:CGRectMake(cx - playSize / 2.0 - innerGap - smallBtn, smallY, smallBtn, smallBtn)];
    [_prevIcon setFrame:CGRectMake(8, 8, 28, 28)];

    [_nextBtn setFrame:CGRectMake(cx + playSize / 2.0 + innerGap, smallY, smallBtn, smallBtn)];
    [_nextIcon setFrame:CGRectMake(8, 8, 28, 28)];

    [_shuffleBtn setFrame:CGRectMake(padX - 10, smallY, smallBtn, smallBtn)];
    [_shuffleIcon setFrame:CGRectMake(10, 8, 24, 24)];
    [_shuffleDot setFrame:CGRectMake((smallBtn - 4) / 2.0, smallBtn - 7, 4, 4)];

    [_repeatBtn setFrame:CGRectMake(box.size.width - padX + 10 - smallBtn, smallY, smallBtn, smallBtn)];
    [_repeatIcon setFrame:CGRectMake(10, 8, 24, 24)];
    [_repeatDot setFrame:CGRectMake((smallBtn - 4) / 2.0, smallBtn - 7, 4, 4)];

    [self layoutDrawerFrame];
}

- (void)handleArtPan:(UIPanGestureRecognizer *)gesture {
    CGPoint translation = [gesture translationInView:[self view]];
    CGRect frame = [_artShadowBox frame];
    CGFloat width = [[self view] bounds].size.width;

    if ([gesture state] == UIGestureRecognizerStateBegan) {
        _artPanStartX = frame.origin.x;
        BOOL prev = translation.x > 0;
        YTMAudioEngine *engine = [YTMAudioEngine shared];
        NSInteger idx = engine.currentIndex;
        NSInteger targetIdx = prev ? idx - 1 : idx + 1;
        if (targetIdx >= 0 && targetIdx < [engine.queue count]) {
            YTMItem *nextItem = [engine.queue objectAtIndex:targetIdx];
            [YTImageLoader loadInto:_nextArtworkView url:nextItem.thumbnail targetWidth:544];
            CGRect nextFrame = frame;
            nextFrame.origin.x = prev ? (frame.origin.x - width) : (frame.origin.x + width);
            [_nextArtShadowBox setFrame:nextFrame];
            [_nextArtworkView setFrame:CGRectMake(0, 0, frame.size.width, frame.size.height)];
            [_nextArtShadowBox setHidden:NO];
        }
    } else if ([gesture state] == UIGestureRecognizerStateChanged) {
        CGRect newFrame = frame;
        newFrame.origin.x = _artPanStartX + translation.x;
        [_artShadowBox setFrame:newFrame];

        BOOL prev = translation.x > 0;
        CGRect nextFrame = [_nextArtShadowBox frame];
        CGFloat baseNextX = prev ? (_artPanStartX - width) : (_artPanStartX + width);
        nextFrame.origin.x = baseNextX + translation.x;
        [_nextArtShadowBox setFrame:nextFrame];
    } else if ([gesture state] == UIGestureRecognizerStateEnded ||
               [gesture state] == UIGestureRecognizerStateCancelled) {
        BOOL shouldSwipe = ABS(translation.x) > width / 3.0;
        BOOL toRight = translation.x > 0;

        YTMAudioEngine *engine = [YTMAudioEngine shared];
        BOOL hasTarget = toRight ? (engine.currentIndex > 0) : (engine.currentIndex + 1 < [engine.queue count]);

        if (shouldSwipe && hasTarget) {
            if (toRight) {
                [engine playPrevious];
            } else {
                [engine playNext];
            }
            CGFloat targetX = toRight ? width : -width;
            [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
                CGRect f = frame;
                f.origin.x = targetX;
                [_artShadowBox setFrame:f];

                CGRect nf = [_nextArtShadowBox frame];
                nf.origin.x = _artPanStartX;
                [_nextArtShadowBox setFrame:nf];
            } completion:^(BOOL finished) {
                [_nextArtShadowBox setHidden:YES];
                [self refreshState];
            }];
        } else {
            [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionCurveLinear animations:^{
                CGRect f = frame;
                f.origin.x = _artPanStartX;
                [_artShadowBox setFrame:f];

                BOOL prev = translation.x > 0;
                CGRect nf = [_nextArtShadowBox frame];
                nf.origin.x = prev ? (_artPanStartX - width) : (_artPanStartX + width);
                [_nextArtShadowBox setFrame:nf];
            } completion:^(BOOL finished) {
                [_nextArtShadowBox setHidden:YES];
            }];
        }
    }
}

@end
