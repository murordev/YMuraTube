#import "YTMNowPlayingViewController.h"

#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>

#import "YTImageLoader.h"
#import "YTMAudioEngine.h"
#import "YTMModels.h"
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
        return YTColor(0x1E1E24);
    }

    const int side = 8;
    unsigned char raw[8 * 8 * 4];
    memset(raw, 0, sizeof(raw));

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(raw, side, side, 8, side * 4, cs,
                                             kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(cs);
    if (ctx == NULL) {
        return YTColor(0x1E1E24);
    }

    CGContextSetInterpolationQuality(ctx, kCGInterpolationMedium);
    CGContextDrawImage(ctx, CGRectMake(0, 0, side, side), [image CGImage]);
    CGContextRelease(ctx);

    double bestScore = -1.0;
    double bestR = 0.14, bestG = 0.14, bestB = 0.18;

    for (int i = 0; i < side * side; i++) {
        double r = raw[i * 4 + 0] / 255.0;
        double g = raw[i * 4 + 1] / 255.0;
        double b = raw[i * 4 + 2] / 255.0;
        double mx = MAX(r, MAX(g, b));
        double mn = MIN(r, MIN(g, b));
        double sat = (mx > 0.01) ? (mx - mn) / mx : 0.0;
        double lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        // Предпочитаем насыщенные, но не выжженные тона.
        double score = sat * 2.0 + (1.0 - fabs(lum - 0.45));
        if (score > bestScore) {
            bestScore = score;
            bestR = r;
            bestG = g;
            bestB = b;
        }
    }

    // Затемняем до глубокого, читаемого для белого текста оттенка.
    double maxComp = MAX(bestR, MAX(bestG, bestB));
    double scale = (maxComp > 0.05) ? MIN(1.0, 0.36 / maxComp) : 1.0;
    bestR = MAX(0.05, bestR * scale);
    bestG = MAX(0.05, bestG * scale);
    bestB = MAX(0.07, bestB * scale);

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
    UILabel *_songTabLabel;
    YTTappableView *_videoTabBtn;
    UILabel *_videoTabLabel;
    YTTappableView *_moreBtn;
    UIImageView *_moreIcon;

    // Центральная обложка / видео
    UIView *_artShadowBox;
    YTRoundedImageView *_artworkView;
    AVPlayerLayer *_videoLayer;
    NSString *_lastArtUrl;

    // Инфо + лайки
    UILabel *_titleLabel;
    UILabel *_artistLabel;
    UIView *_actionsRow;
    YTTappableView *_likeBtn;
    UIImageView *_likeIcon;
    YTTappableView *_dislikeBtn;
    UIImageView *_dislikeIcon;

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
    UIView *_drawerHeader;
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
    NSInteger _drawerTab; // 0 = Далее, 1 = Текст, 2 = Похожие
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

    _topTintColor = YTColor(0x1E1E24);
    _bgGradient = [CAGradientLayer layer];
    [_bgGradient setColors:@[
        (id)[_topTintColor CGColor],
        (id)[YTColor(0x0D0D10) CGColor],
        (id)[YTColor(0x030303) CGColor]
    ]];
    [_bgGradient setLocations:@[@0.0, @0.55, @1.0]];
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

    _modePill = [[UIView alloc] initWithFrame:CGRectZero];
    [_modePill setBackgroundColor:YTColor(0x1EFFFFFF)];
    [[_modePill layer] setCornerRadius:15];
    [_topBar addSubview:_modePill];

    _songTabBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [[_songTabBtn layer] setCornerRadius:13];
    _songTabLabel = YTLabel(YTFontMedium(13), [UIColor whiteColor], 1);
    [_songTabLabel setText:@"Трек"];
    [_songTabLabel setTextAlignment:NSTextAlignmentCenter];
    [_songTabBtn addSubview:_songTabLabel];
    [_modePill addSubview:_songTabBtn];

    _videoTabBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [[_videoTabBtn layer] setCornerRadius:13];
    _videoTabLabel = YTLabel(YTFontMedium(13), YTColor(0xCCFFFFFF), 1);
    [_videoTabLabel setText:@"Видео"];
    [_videoTabLabel setTextAlignment:NSTextAlignmentCenter];
    [_videoTabBtn addSubview:_videoTabLabel];
    [_modePill addSubview:_videoTabBtn];

    [_songTabBtn setOnTap:^{ [[YTMAudioEngine shared] setVideoMode:NO]; }];
    [_videoTabBtn setOnTap:^{ [[YTMAudioEngine shared] setVideoMode:YES]; }];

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
    _artShadowBox = [[UIView alloc] initWithFrame:CGRectZero];
    [[_artShadowBox layer] setShadowColor:[[UIColor blackColor] CGColor]];
    [[_artShadowBox layer] setShadowOpacity:0.45];
    [[_artShadowBox layer] setShadowRadius:16];
    [[_artShadowBox layer] setShadowOffset:CGSizeMake(0, 8)];
    [[self view] addSubview:_artShadowBox];

    _artworkView = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_artworkView setCornerRadius:8];
    [_artworkView setPlaceholderColor:YTColor(0x20FFFFFF)];
    [_artShadowBox addSubview:_artworkView];

    _titleLabel = YTLabel(YTMFontDisplayBold(22), [UIColor whiteColor], 2);
    [[self view] addSubview:_titleLabel];

    _artistLabel = YTLabel(YTFontRegular(15), YTColor(0xCCFFFFFF), 1);
    [[self view] addSubview:_artistLabel];

    _actionsRow = [[UIView alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_actionsRow];

    _likeBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_likeBtn setBackgroundColor:YTColor(0x16FFFFFF)];
    [[_likeBtn layer] setCornerRadius:18];
    _likeIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_likeIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_likeIcon setUserInteractionEnabled:NO];
    [_likeBtn addSubview:_likeIcon];
    [_actionsRow addSubview:_likeBtn];

    _dislikeBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_dislikeBtn setBackgroundColor:YTColor(0x16FFFFFF)];
    [[_dislikeBtn layer] setCornerRadius:18];
    _dislikeIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_dislikeIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_dislikeIcon setUserInteractionEnabled:NO];
    [_dislikeBtn addSubview:_dislikeIcon];
    [_actionsRow addSubview:_dislikeBtn];

    [_likeBtn setOnTap:^{ [[YTMAudioEngine shared] rateCurrent:@"like"]; }];
    [_dislikeBtn setOnTap:^{ [[YTMAudioEngine shared] rateCurrent:@"dislike"]; }];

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
    [_drawerView setBackgroundColor:YTColor(0xE8161618)];
    [[_drawerView layer] setCornerRadius:14];
    [[self view] addSubview:_drawerView];

    _drawerTabsBar = [[UIView alloc] initWithFrame:CGRectZero];
    [_drawerView addSubview:_drawerTabsBar];

    NSArray *titles = @[@"ДАЛЕЕ", @"ТЕКСТ", @"ПОХОЖИЕ"];
    NSMutableArray *btns = [NSMutableArray array];
    __weak YTMNowPlayingViewController *weakSelf = self;

    for (NSUInteger i = 0; i < [titles count]; i++) {
        YTTappableView *tb = [[YTTappableView alloc] initWithFrame:CGRectZero];
        UILabel *lbl = YTLabel(YTFontSemiBold(13), YTColor(0x99FFFFFF), 1);
        [lbl setTag:101];
        [lbl setText:[titles objectAtIndex:i]];
        [lbl setTextAlignment:NSTextAlignmentCenter];
        [tb addSubview:lbl];

        NSInteger idx = (NSInteger)i;
        [tb setOnTap:^{
            [weakSelf selectDrawerTab:idx];
        }];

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

#pragma mark Логика шторки

- (void)selectDrawerTab:(NSInteger)tab {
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
    [UIView animateWithDuration:0.26 animations:^{
        [self layoutDrawerFrame];
    }];
    [self updateDrawerTabsAppearance];
}

- (void)updateDrawerTabsAppearance {
    for (NSUInteger i = 0; i < [_drawerTabButtons count]; i++) {
        YTTappableView *tb = [_drawerTabButtons objectAtIndex:i];
        UILabel *lbl = (UILabel *)[tb viewWithTag:101];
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

    // Режим Трек / Видео
    [_songTabBtn setBackgroundColor:!eng.videoMode ? YTColor(0x38FFFFFF) : [UIColor clearColor]];
    [_videoTabBtn setBackgroundColor:eng.videoMode ? YTColor(0x38FFFFFF) : [UIColor clearColor]];
    [_songTabLabel setTextColor:!eng.videoMode ? [UIColor whiteColor] : YTColor(0xBBFFFFFF)];
    [_videoTabLabel setTextColor:eng.videoMode ? [UIColor whiteColor] : YTColor(0xBBFFFFFF)];

    if (eng.videoMode && eng.player != nil) {
        if (_videoLayer == nil) {
            _videoLayer = [AVPlayerLayer playerLayerWithPlayer:eng.player];
            [_videoLayer setVideoGravity:AVLayerVideoGravityResizeAspect];
            [_videoLayer setCornerRadius:8];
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

    // Оценка
    BOOL liked = [eng.rating isEqualToString:@"like"];
    BOOL disliked = [eng.rating isEqualToString:@"dislike"];
    [_likeBtn setBackgroundColor:liked ? [UIColor whiteColor] : YTColor(0x1CFFFFFF)];
    [_likeIcon setImage:YTTintedImage(
        YTImage(liked ? @"ytm_like_on" : @"ytm_like"),
        liked ? [UIColor blackColor] : [UIColor whiteColor])];
    [_dislikeBtn setBackgroundColor:disliked ? [UIColor whiteColor] : YTColor(0x1CFFFFFF)];
    [_dislikeIcon setImage:YTTintedImage(
        YTImage(disliked ? @"ytm_dislike_on" : @"ytm_dislike"),
        disliked ? [UIColor blackColor] : [UIColor whiteColor])];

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
    _topTintColor = color ?: YTColor(0x1E1E24);
    [_bgGradient setColors:@[
        (id)[_topTintColor CGColor],
        (id)[YTColor(0x0D0D10) CGColor],
        (id)[YTColor(0x030303) CGColor]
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

#pragma mark Скраббер и меню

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
    CGFloat topY = _drawerOpen ? (YTStatusBarHeight() + 56) : (box.size.height - 54);
    [_drawerView setFrame:CGRectMake(0, topY, box.size.width, box.size.height - topY)];

    CGRect db = [_drawerView bounds];
    [_drawerTabsBar setFrame:CGRectMake(0, 0, db.size.width, 50)];
    CGFloat tw = floor(db.size.width / 3.0);
    for (NSUInteger i = 0; i < [_drawerTabButtons count]; i++) {
        YTTappableView *tb = [_drawerTabButtons objectAtIndex:i];
        [tb setFrame:CGRectMake(i * tw, 0, tw, 50)];
        UILabel *lbl = (UILabel *)[tb viewWithTag:101];
        [lbl setFrame:CGRectMake(0, 0, tw, 50)];
    }

    CGRect body = CGRectMake(0, 52, db.size.width, MAX(0, db.size.height - 52));
    [_queueTable setFrame:body];
    [_lyricsScroll setFrame:body];
    [_relatedTable setFrame:body];
    [_drawerSpinner setFrame:CGRectMake((db.size.width - 30) / 2.0,
                                        52 + (body.size.height - 30) / 2.0, 30, 30)];
    [_drawerEmptyLabel setFrame:CGRectMake(24, 52 + (body.size.height - 44) / 2.0,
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

    CGFloat pillW = 148;
    [_modePill setFrame:CGRectMake((box.size.width - pillW) / 2.0, 9, pillW, 30)];
    [_songTabBtn setFrame:CGRectMake(2, 2, 72, 26)];
    [_songTabLabel setFrame:CGRectMake(0, 0, 72, 26)];
    [_videoTabBtn setFrame:CGRectMake(74, 2, 72, 26)];
    [_videoTabLabel setFrame:CGRectMake(0, 0, 72, 26)];

    CGFloat padX = 24;
    CGFloat contentW = box.size.width - padX * 2;
    CGFloat bottomReserved = 54;
    CGFloat availH = box.size.height - (topPad + 48) - bottomReserved;

    CGFloat minTitleH = ceil([[_titleLabel font] lineHeight]);
    CGFloat th = YTTextHeight([_titleLabel text], [_titleLabel font], contentW - 88, 2);
    if (th < minTitleH) { th = minTitleH; }

    // Подбираем размер обложки с учётом высоты 1- или 2-строчного названия
    CGFloat controlsH = th + 30 + 48 + 68 + 14;
    CGFloat artSide = MIN(contentW, MAX(150, availH - controlsH - 18));
    CGFloat artX = floor((box.size.width - artSide) / 2.0);
    CGFloat artY = topPad + 54 + MAX(0, floor((availH - artSide - controlsH) / 2.0));

    [_artShadowBox setFrame:CGRectMake(artX, artY, artSide, artSide)];
    [_artworkView setFrame:CGRectMake(0, 0, artSide, artSide)];
    if (_videoLayer != nil) {
        [_videoLayer setFrame:CGRectMake(0, 0, artSide, artSide)];
    }

    CGFloat y = artY + artSide + 18;
    [_titleLabel setFrame:CGRectMake(padX, y, contentW - 88, th)];
    [_artistLabel setFrame:CGRectMake(padX, y + th + 3, contentW - 88, 20)];

    [_actionsRow setFrame:CGRectMake(box.size.width - padX - 80, y + 2, 80, 36)];
    [_likeBtn setFrame:CGRectMake(0, 0, 36, 36)];
    [_likeIcon setFrame:CGRectMake(8, 8, 20, 20)];
    [_dislikeBtn setFrame:CGRectMake(44, 0, 36, 36)];
    [_dislikeIcon setFrame:CGRectMake(8, 8, 20, 20)];

    y = y + th + 30;
    [_slider setFrame:CGRectMake(padX, y, contentW, 24)];
    [_elapsedLabel setFrame:CGRectMake(padX, y + 24, 80, 16)];
    [_durationLabel setFrame:CGRectMake(box.size.width - padX - 80, y + 24, 80, 16)];

    CGFloat transY = y + 48;
    CGFloat playSize = 68;
    [_playBtn setFrame:CGRectMake((box.size.width - playSize) / 2.0, transY, playSize, playSize)];
    [_playIcon setFrame:CGRectMake((playSize - 34) / 2.0, (playSize - 34) / 2.0, 34, 34)];
    [_spinner setFrame:CGRectMake((playSize - 28) / 2.0, (playSize - 28) / 2.0, 28, 28)];

    CGFloat smallBtn = 44;
    CGFloat smallY = transY + (playSize - smallBtn) / 2.0;
    CGFloat cx = box.size.width / 2.0;
    CGFloat gap = MIN(68, (contentW - playSize) / 4.0);

    [_prevBtn setFrame:CGRectMake(cx - playSize / 2.0 - gap - smallBtn / 2.0, smallY, smallBtn, smallBtn)];
    [_prevIcon setFrame:CGRectMake(8, 8, 28, 28)];

    [_nextBtn setFrame:CGRectMake(cx + playSize / 2.0 + gap - smallBtn / 2.0, smallY, smallBtn, smallBtn)];
    [_nextIcon setFrame:CGRectMake(8, 8, 28, 28)];

    [_shuffleBtn setFrame:CGRectMake(padX - 8, smallY, smallBtn, smallBtn)];
    [_shuffleIcon setFrame:CGRectMake(10, 8, 24, 24)];
    [_shuffleDot setFrame:CGRectMake((smallBtn - 4) / 2.0, smallBtn - 7, 4, 4)];

    [_repeatBtn setFrame:CGRectMake(box.size.width - padX + 8 - smallBtn, smallY, smallBtn, smallBtn)];
    [_repeatIcon setFrame:CGRectMake(10, 8, 24, 24)];
    [_repeatDot setFrame:CGRectMake((smallBtn - 4) / 2.0, smallBtn - 7, 4, 4)];

    [self layoutDrawerFrame];
}

@end
