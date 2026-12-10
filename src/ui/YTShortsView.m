#import "YTSimpleScreens.h"
#import "YTStrings.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import "YTApi.h"
#import "YTAuth.h"
#import "YTHlsProxy.h"
#import "YTImageLoader.h"
#import "YTMetrics.h"
#import "YTMiniPlayer.h"
#import "YTRoundedImageView.h"
#import "YTSettings.h"
#import "YTSettingsSheet.h"
#import "YTJson.h"
#import "YTStreams.h"
#import "YTTheme.h"
#import "YTUtil.h"
#import "YTVideoItem.h"
#import "YTWebAuth.h"
#import "YTDislikes.h"
static const CGFloat YTShortSide = 14;
static const CGFloat YTShortButtons = 82;
static const CGFloat YTShortButton = 34;
static const CGFloat YTShortIcon = 24;
static const CGFloat YTShortAvatar = 30;
static const CGFloat YTShortGap = 14;
#pragma mark - Страница
@interface YTShortPage : UIView
@property (nonatomic, strong) YTVideoItem *item;
- (void)showThumbnail;
- (void)attachLayer:(CALayer *)layer;
- (void)setBusy:(BOOL)busy;
- (void)dropThumbnail;
- (void)restoreThumbnailIfNeeded;
- (BOOL)isBusy;
- (void)applyTitle:(NSString *)title channel:(NSString *)channel;
- (void)setTopActions:(NSArray *)actions;
- (UIView *)shareButton;
- (void)setRailActions:(NSArray *)actions;
- (void)applyLikes:(NSString *)likes comments:(NSString *)comments;
- (void)applyDislikes:(NSString *)dislikes;
- (void)applyAvatar:(NSString *)url;
- (void)applyLiked:(BOOL)liked disliked:(BOOL)disliked;
- (void)applyProgress:(CGFloat)share;
+ (CGFloat)progressStrip;
@end
@implementation YTShortPage {
    YTRoundedImageView *_thumb;
    UIView *_videoHost;
    YTRoundedImageView *_avatar;
    UILabel *_channel;
    UILabel *_title;
    NSMutableArray *_buttons;
    UILabel *_likeCount;
    UILabel *_dislikeCount;
    UILabel *_commentCount;
    NSMutableArray *_topButtons;
    UIView *_progressTrack;
    UIView *_progressFill;
    YTLoadingRing *_busy;
    BOOL _busyNow;
    BOOL _thumbLoaded;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    _buttons = [NSMutableArray array];
    [self setBackgroundColor:YTColor(0x0F0F0F)];
    _thumb = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_thumb setPlaceholderColor:YTColor(0x0F0F0F)];
    [self addSubview:_thumb];
    _videoHost = [[UIView alloc] initWithFrame:CGRectZero];
    [_videoHost setBackgroundColor:[UIColor clearColor]];
    [_videoHost setHidden:YES];
    [self addSubview:_videoHost];
    _avatar = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_avatar setCircular:YES];
    [_avatar setPlaceholderColor:[UIColor colorWithWhite:1 alpha:0.2]];
    [self addSubview:_avatar];
    _channel = YTLabel(YTFontSemiBold(14), [UIColor whiteColor], 1);
    [self addSubview:_channel];
    _title = YTLabel(YTFontRegular(12), [UIColor whiteColor], 2);
    [self addSubview:_title];
    NSArray *icons = [NSArray arrayWithObjects:
        @"pl_like", @"pl_dislike", @"pl_comments", @"pl_send", nil];
    for (NSString *icon in icons) {
        YTTappableView *host = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [host setHighlights:NO];
        [self addSubview:host];
        UIImageView *button = [[UIImageView alloc] initWithFrame:CGRectZero];
        [button setUserInteractionEnabled:NO];
        [button setContentMode:UIViewContentModeScaleAspectFit];
        [button setImage:YTDarkIcon(icon)];
        [host addSubview:button];
        [_buttons addObject:host];
    }
    _likeCount = YTLabel(YTFontRegular(10), [UIColor whiteColor], 1);
    [_likeCount setTextAlignment:NSTextAlignmentCenter];
    [self addSubview:_likeCount];
    _commentCount = YTLabel(YTFontRegular(10), [UIColor whiteColor], 1);
    [_commentCount setTextAlignment:NSTextAlignmentCenter];
    [self addSubview:_commentCount];
    _dislikeCount = YTLabel(YTFontRegular(10), [UIColor whiteColor], 1);
    [_dislikeCount setTextAlignment:NSTextAlignmentCenter];
    [self addSubview:_dislikeCount];
    _progressTrack = [[UIView alloc] initWithFrame:CGRectZero];
    [_progressTrack setBackgroundColor:[UIColor colorWithWhite:1 alpha:0.3]];
    [_progressTrack setHidden:YES];
    [self addSubview:_progressTrack];
    _progressFill = [[UIView alloc] initWithFrame:CGRectZero];
    [_progressFill setBackgroundColor:[UIColor whiteColor]];
    [_progressFill setHidden:YES];
    [self addSubview:_progressFill];
    _topButtons = [NSMutableArray array];
    NSArray *top = [NSArray arrayWithObjects:@"search", @"pl_settings", @"more", nil];
    for (NSString *icon in top) {
        YTTappableView *button = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [button setHighlights:NO];
        UIImageView *glyph = [[UIImageView alloc] initWithFrame:CGRectZero];
        [glyph setContentMode:UIViewContentModeScaleAspectFit];
        [glyph setImage:YTDarkIcon(icon)];
        [glyph setUserInteractionEnabled:NO];
        [button addSubview:glyph];
        [self addSubview:button];
        [_topButtons addObject:button];
    }
    _busy = [[YTLoadingRing alloc] initWithFrame:CGRectZero];
    [self addSubview:_busy];
    return self;
}
- (void)setTopActions:(NSArray *)actions {
    for (NSUInteger i = 0; i < [_topButtons count] && i < [actions count]; i++) {
        [[_topButtons objectAtIndex:i] setOnTap:[actions objectAtIndex:i]];
    }
}
- (UIView *)shareButton {
    return ([_buttons count] > 3) ? [_buttons objectAtIndex:3] : self;
}
- (void)setRailActions:(NSArray *)actions {
    for (NSUInteger i = 0; i < [_buttons count] && i < [actions count]; i++) {
        [[_buttons objectAtIndex:i] setOnTap:[actions objectAtIndex:i]];
    }
}
+ (CGFloat)progressStrip {
    return 28;
}
- (void)applyProgress:(CGFloat)share {
    BOOL known = (share >= 0);
    [_progressTrack setHidden:!known];
    [_progressFill setHidden:!known];
    if (!known) {
        return;
    }
    CGRect box = [self bounds];
    CGFloat height = 2;
    CGFloat top = box.size.height - height;
    [_progressTrack setFrame:CGRectMake(0, top, box.size.width, height)];
    [_progressFill setFrame:CGRectMake(0, top,
                                       box.size.width * MIN(MAX(share, 0), 1), height)];
}
- (void)applyAvatar:(NSString *)url {
    if ([url length] == 0) {
        return;
    }
    [YTImageLoader loadInto:_avatar url:url targetWidth:YTShortAvatar];
}
- (void)applyLiked:(BOOL)liked disliked:(BOOL)disliked {
    if ([_buttons count] < 2) {
        return;
    }
    UIView *like = [_buttons objectAtIndex:0];
    UIView *dislike = [_buttons objectAtIndex:1];
    [(UIImageView *)[[like subviews] objectAtIndex:0]
        setImage:YTDarkIcon(liked ? @"pl_like_on" : @"pl_like")];
    [(UIImageView *)[[dislike subviews] objectAtIndex:0]
        setImage:YTDarkIcon(disliked ? @"pl_dislike_on" : @"pl_dislike")];
}
- (void)applyLikes:(NSString *)likes comments:(NSString *)comments {
    [_likeCount setText:likes];
    [_commentCount setText:comments];
    [self setNeedsLayout];
}
- (void)applyDislikes:(NSString *)dislikes {
    [_dislikeCount setText:dislikes];
    [self setNeedsLayout];
}
- (void)setItem:(YTVideoItem *)item {
    _item = item;
    [_title setText:[item.title isEqualToString:@"Shorts"] ? @"" : item.title];
    [_channel setText:item.channelTitle];
    _thumbLoaded = YES;
    [YTImageLoader loadInto:_thumb
                        url:item.thumbnail
                targetWidth:[[UIScreen mainScreen] bounds].size.width];
    [YTImageLoader loadInto:_avatar url:item.channelThumbnail targetWidth:YTShortAvatar];
    [self showThumbnail];
}
- (void)applyTitle:(NSString *)title channel:(NSString *)channel {
    if ([title length] > 0) {
        [_title setText:title];
        _item.title = title;
    }
    if ([channel length] > 0) {
        [_channel setText:channel];
        _item.channelTitle = channel;
    }
}
- (void)dropThumbnail {
    [_thumb setImage:nil];
    _thumbLoaded = NO;
}
- (void)restoreThumbnailIfNeeded {
    if (_thumbLoaded || _item == nil || [_item.thumbnail length] == 0) {
        return;
    }
    _thumbLoaded = YES;
    [YTImageLoader loadInto:_thumb
                        url:_item.thumbnail
                targetWidth:[[UIScreen mainScreen] bounds].size.width];
}
- (void)showThumbnail {
    [_videoHost setHidden:YES];
    [_thumb setHidden:NO];
    for (CALayer *layer in [[[_videoHost layer] sublayers] copy]) {
        [layer removeFromSuperlayer];
    }
}
- (void)attachLayer:(CALayer *)layer {
    for (CALayer *old in [[[_videoHost layer] sublayers] copy]) {
        [old removeFromSuperlayer];
    }
    [layer setFrame:[_videoHost bounds]];
    [[_videoHost layer] addSublayer:layer];
    [_videoHost setHidden:NO];
}
- (BOOL)isBusy {
    return _busyNow;
}
- (void)setBusy:(BOOL)busy {
    _busyNow = busy;
    if (busy) {
        [_busy start];
    } else {
        [_busy stop];
    }
    [_busy setHidden:!busy];
}
- (void)layoutSubviews {
    CGRect box = [self bounds];
    [_thumb setFrame:box];
    [_videoHost setFrame:box];
    for (CALayer *layer in [[_videoHost layer] sublayers]) {
        [layer setFrame:[_videoHost bounds]];
    }
    [_busy setFrame:CGRectMake(box.size.width / 2 - 18, box.size.height / 2 - 18, 36, 36)];
    CGFloat side = 34;
    CGFloat right = box.size.width - 12;
    CGFloat top = YTStatusBarHeight() + 2;
    for (NSInteger i = [_topButtons count] - 1; i >= 0; i--) {
        YTTappableView *button = [_topButtons objectAtIndex:(NSUInteger)i];
        [button setFrame:CGRectMake(right - side, top, side, side)];
        CGFloat glyph = (i == 1) ? 22 : 24;
        [[[button subviews] objectAtIndex:0]
            setFrame:CGRectMake((side - glyph) / 2, (side - glyph) / 2, glyph, glyph)];
        right -= side + 12;
    }
    CGFloat x = box.size.width - 12 - YTShortButton;
    CGFloat y = box.size.height - 18 - YTShortButton;
    for (NSInteger i = [_buttons count] - 1; i >= 0; i--) {
        YTTappableView *button = [_buttons objectAtIndex:(NSUInteger)i];
        UILabel *count = nil;
        if (i == 0) { count = _likeCount; }
        else if (i == 1) { count = _dislikeCount; }
        else if (i == 2) { count = _commentCount; }
        BOOL titled = ([[count text] length] > 0);
        CGFloat iconTop = titled ? 0 : (YTShortButton - YTShortIcon) / 2;
        [button setFrame:CGRectMake(x, y, YTShortButton, YTShortButton)];
        [[[button subviews] objectAtIndex:0]
            setFrame:CGRectMake((YTShortButton - YTShortIcon) / 2,
                                iconTop, YTShortIcon, YTShortIcon)];
        if (titled) {
            [count setFrame:CGRectMake(x - 6, y + YTShortIcon + 1,
                                       YTShortButton + 12, 12)];
        }
        y -= YTShortButton + YTShortGap;
    }
    CGFloat textRight = box.size.width - YTShortButtons;
    CGFloat textWidth = textRight - YTShortSide;
    CGFloat titleHeight = 32;
    CGFloat bottom = box.size.height - 16;
    [_title setFrame:CGRectMake(YTShortSide, bottom - titleHeight, textWidth, titleHeight)];
    CGFloat rowTop = bottom - titleHeight - 6 - YTShortButton;
    [_avatar setFrame:CGRectMake(YTShortSide, rowTop + (YTShortButton - YTShortAvatar) / 2,
                                 YTShortAvatar, YTShortAvatar)];
    [_channel setFrame:CGRectMake(YTShortSide + 42 + 8, rowTop,
                                  textWidth - 42 - 8, YTShortButton)];
}
@end
#pragma mark - Раздел
@interface YTShortsView () <UIScrollViewDelegate>
@end
@interface YTShortsView () <UIGestureRecognizerDelegate>
@end
@implementation YTShortsView {
    UIScrollView *_pager;
    NSMutableArray *_pages;
    NSMutableArray *_items;
    YTStatusView *_status;
    YTGeneration *_generation;
    AVPlayer *_player;
    id _timeObserver;
    NSTimer *_stallTimer;
    NSTimeInterval _stallSeen;
    NSTimeInterval _stalledFor;
    BOOL _stalled;
    NSInteger _droppedSeen;
    YTCommentsSheet *_commentsSheet;
    YTSettingsSheet *_settings;
    NSInteger _settingsPage;
    NSString *_audioTrack;
    NSDictionary *_playerJson;
    float _rate;
    NSMutableDictionary *_commentTokens;
    NSMutableDictionary *_ratings;
    NSInteger _refusalRetries;
    BOOL _warnedAboutAddress;
    BOOL _warnedAboutGate;
    UIAlertView *_gateAlert;
    AVPlayerLayer *_playerLayer;
    UILabel *_notice;
    NSString *_sequence;
    NSInteger _current;
    BOOL _loaded;
    NSString *_identityMark;
    BOOL _loadingMore;
    NSInteger _stuckWatch;
    NSTimeInterval _loadStartedAt;
    NSTimeInterval _freshTriedAt;
}
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    _pages = [NSMutableArray array];
    _items = [NSMutableArray array];
    _generation = [[YTGeneration alloc] init];
    _commentTokens = [NSMutableDictionary dictionary];
    _ratings = [NSMutableDictionary dictionary];
    _current = -1;
    _rate = 1.0f;
    [self setBackgroundColor:YTColor(0x0F0F0F)];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self action:@selector(tapped:)];
    [tap setDelegate:self];
    [self addGestureRecognizer:tap];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(releaseHeavy)
                                                 name:YTReleaseHeavyNotification
                                               object:nil];
    _pager = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_pager setPagingEnabled:YES];
    [_pager setShowsVerticalScrollIndicator:NO];
    [_pager setDelegate:self];
    [self addSubview:_pager];
    _status = [[YTStatusView alloc] initWithFrame:CGRectZero];
    [self addSubview:_status];
    _identityMark = [[YTApi identityMark] copy];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(authChanged)
                                                 name:YTAuthChangedNotification
                                               object:nil];
    return self;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stop];
    [_gateAlert setDelegate:nil];
}
- (void)authChanged {
    NSString *now = [YTApi identityMark];
    if ([now isEqualToString:_identityMark]) {
        return;
    }
    _identityMark = [now copy];
    if (!_loaded) {
        return;
    }
    [self stop];
    [_generation next];
    _loaded = NO;
    _current = -1;
    _sequence = nil;
    [_items removeAllObjects];
    [_commentTokens removeAllObjects];
    [_ratings removeAllObjects];
    [self rebuild];
    if ([self window] != nil) {
        [self activate];
    }
}
#pragma mark Загрузка
- (void)activate {
    if ([YTMiniPlayer isActive]) {
        NSLog(@"[YouTube/Мини] Открыты Shorts — закрываем окно");
        [YTMiniPlayer close];
    }
    if (_loaded) {
        [self playCurrent];
        return;
    }
    _loaded = YES;
    NSInteger generation = [_generation next];
    [_status showBusy];
    YTAsync(^{
        NSDictionary *feed = [YTApi shorts:nil];
        YTMain(^{
            if (![_generation isCurrent:generation]) {
                return;
            }
            NSArray *items = [feed objectForKey:@"items"];
            [_items removeAllObjects];
            [_items addObjectsFromArray:items];
            _sequence = [feed objectForKey:@"sequence"];
            if ([_items count] == 0) {
                _loaded = NO;
                [_status showOffline:YTLoc(@"Shorts не загрузились")
                                hint:YTLoc(@"Проверьте подключение и попробуйте снова")
                         actionTitle:YTLoc(@"Повторить")
                              action:^{
                    [self activate];
                }];
                return;
            }
            [_status hide];
            [self rebuild];
            _current = -1;
            [self showPage:0];
        });
    });
}
- (void)startWithItem:(YTVideoItem *)item {
    if (item == nil) {
        return;
    }
    if ([YTMiniPlayer isActive]) {
        NSLog(@"[YouTube/Мини] Открыты Shorts — закрываем окно");
        [YTMiniPlayer close];
    }
    [self stop];
    NSInteger generation = [_generation next];
    _loaded = YES;
    _current = -1;
    _sequence = nil;
    [_items removeAllObjects];
    [_commentTokens removeAllObjects];
    [_ratings removeAllObjects];
    [_items addObject:item];
    [_status hide];
    [self rebuild];
    [self showPage:0];
    NSString *pass = item.shortsSequence;
    if ([pass length] == 0) {
        return;
    }
    YTAsync(^{
        NSDictionary *feed = [YTApi shorts:pass];
        YTMain(^{
            if (![_generation isCurrent:generation]) {
                return;
            }
            NSArray *items = [feed objectForKey:@"items"];
            if ([items count] == 0) {
                return;
            }
            [_items removeAllObjects];
            [_items addObjectsFromArray:items];
            _sequence = [feed objectForKey:@"sequence"];
            [self rebuild];
            if (![[[_items objectAtIndex:0] videoId] isEqualToString:item.videoId]) {
                [_items insertObject:item atIndex:0];
                [self rebuild];
            }
            _current = -1;
            [self showPage:0];
        });
    });
}
- (void)deactivate {
    [self stop];
    if (_current >= 0 && _current < (NSInteger)[_pages count]) {
        [[_pages objectAtIndex:(NSUInteger)_current] showThumbnail];
    }
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
       shouldReceiveTouch:(UITouch *)touch {
    if ([_commentsSheet isOpen] || [_settings isOpen]) {
        return NO;
    }
    UIView *view = [touch view];
    while (view != nil && view != self) {
        if ([view isKindOfClass:[YTTappableView class]]) {
            return NO;
        }
        view = [view superview];
    }
    return YES;
}
- (void)tapped:(UITapGestureRecognizer *)tap {
    if (_player == nil) {
        return;
    }
    CGPoint point = [tap locationInView:self];
    CGFloat bottom = [_pager frame].origin.y + [_pager frame].size.height;
    if (point.y >= bottom - [YTShortPage progressStrip] && point.y <= bottom) {
        NSTimeInterval length = CMTimeGetSeconds([[_player currentItem] duration]);
        if (length > 0 && !isnan(length)) {
            CGFloat share = point.x / [self bounds].size.width;
            [_player seekToTime:
                CMTimeMakeWithSeconds(length * MIN(MAX(share, 0), 1), 600)];
        }
        return;
    }
    if ([_player rate] > 0) {
        [_player pause];
    } else if (_rate > 0 && _rate != 1.0f) {
        [_player setRate:_rate];
    } else {
        [_player play];
    }
}
- (void)showBusy:(BOOL)busy {
    if (_current < 0 || _current >= (NSInteger)[_pages count]) {
        return;
    }
    [[_pages objectAtIndex:(NSUInteger)_current] setBusy:busy];
}
- (void)startStallWatch {
    [self stopStallWatch];
    _stallSeen = -1;
    _stalledFor = 0;
    _droppedSeen = 0;
    _stallTimer = [NSTimer scheduledTimerWithTimeInterval:0.25
                                                   target:self
                                                 selector:@selector(watchStall)
                                                 userInfo:nil
                                                  repeats:YES];
}
- (void)stopStallWatch {
    [_stallTimer invalidate];
    _stallTimer = nil;
    if (_stalled) {
        _stalled = NO;
        [self showBusy:NO];
    }
}
- (void)watchStall {
    if (_player == nil) {
        return;
    }
    NSTimeInterval now = CMTimeGetSeconds([_player currentTime]);
    if (isnan(now) || isinf(now) || now < 0) {
        now = 0;
    }
    [self reportDroppedFrames];
    BOOL playing = ([_player rate] > 0);
    BOOL moved = (now > _stallSeen + 0.01);
    _stallSeen = now;
    if (!playing || moved) {
        _stalledFor = 0;
        if (_stalled) {
            _stalled = NO;
            [self showBusy:NO];
        }
        return;
    }
    _stalledFor += 0.25;
    if (_stalledFor >= 0.5 && !_stalled) {
        _stalled = YES;
        [self showBusy:YES];
    }
}
- (void)reportDroppedFrames {
    AVPlayerItem *item = [_player currentItem];
    AVPlayerItemAccessLog *log = [item accessLog];
    NSArray *events = [log events];
    if ([events count] == 0) {
        return;
    }
    NSInteger dropped = 0;
    for (AVPlayerItemAccessLogEvent *event in events) {
        if ([event numberOfDroppedVideoFrames] > 0) {
            dropped += [event numberOfDroppedVideoFrames];
        }
    }
    if (dropped <= _droppedSeen) {
        return;
    }
    NSLog(@"[YouTube/Shorts] Брошено кадров: %ld (было %ld) — разборщик "
          @"не успевает за временем",
          (long)dropped, (long)_droppedSeen);
    _droppedSeen = dropped;
}
- (void)refreshProgress {
    if (_current < 0 || _current >= (NSInteger)[_pages count]) {
        return;
    }
    YTShortPage *page = [_pages objectAtIndex:(NSUInteger)_current];
    NSTimeInterval length = CMTimeGetSeconds([[_player currentItem] duration]);
    NSTimeInterval now = CMTimeGetSeconds([_player currentTime]);
    if (length <= 0 || isnan(length) || isnan(now)) {
        [page applyProgress:-1];
        return;
    }
    [page applyProgress:(CGFloat)(now / length)];
}
- (void)stop {
    [_generation next];
    [self stopStallWatch];
    if (_player == nil) {
        return;
    }
    [[NSNotificationCenter defaultCenter]
        removeObserver:self
                  name:AVPlayerItemDidPlayToEndTimeNotification
                object:nil];
    [_player pause];
    if (_timeObserver != nil) {
        [_player removeTimeObserver:_timeObserver];
        _timeObserver = nil;
    }
    _player = nil;
    _playerLayer = nil;
    [[YTHlsProxy shared] close];
}
- (void)loadMore {
    NSTimeInterval nowStamp = [NSDate timeIntervalSinceReferenceDate];
    if (_loadingMore) {
        if (_loadStartedAt > 0 && nowStamp - _loadStartedAt < 20.0) {
            return;
        }
        NSLog(@"[YouTube/Shorts] Прежняя загрузка ленты молчит %.0f с — "
              @"спрашиваем заново", nowStamp - _loadStartedAt);
    }
    if ([_sequence length] == 0) {
        if (_freshTriedAt > 0
            && [NSDate timeIntervalSinceReferenceDate] - _freshTriedAt < 10.0) {
            return;
        }
        _freshTriedAt = [NSDate timeIntervalSinceReferenceDate];
        NSLog(@"[YouTube/Shorts] Ряд кончился — просим новый");
    }
    _loadingMore = YES;
    _loadStartedAt = nowStamp;
    NSInteger generation = [_generation current];
    NSString *sequence = _sequence;
    YTAsync(^{
        NSDictionary *feed = [YTApi shorts:sequence];
        YTMain(^{
            _loadingMore = NO;
            if (![_generation isCurrent:generation]) {
                return;
            }
            NSArray *items = [feed objectForKey:@"items"];
            if ([items count] == 0) {
                NSLog(@"[YouTube/Shorts] Страница пуста, всего роликов %lu",
                      (unsigned long)[_items count]);
                _sequence = nil;
                return;
            }
            _sequence = [feed objectForKey:@"sequence"];
            NSMutableSet *have = [NSMutableSet set];
            for (YTVideoItem *known in _items) {
                if ([known.videoId length] > 0) {
                    [have addObject:known.videoId];
                }
            }
            NSMutableArray *fresh = [NSMutableArray array];
            for (YTVideoItem *candidate in items) {
                if ([candidate.videoId length] > 0
                    && ![have containsObject:candidate.videoId]) {
                    [fresh addObject:candidate];
                    [have addObject:candidate.videoId];
                }
            }
            NSLog(@"[YouTube/Shorts] Страница: пришло %lu, новых %lu, "
                  @"всего %lu, продолжение %@",
                  (unsigned long)[items count], (unsigned long)[fresh count],
                  (unsigned long)([_items count] + [fresh count]),
                  [_sequence length] > 0 ? @"есть" : @"нет — начнём новый ряд");
            if ([fresh count] == 0) {
                return;
            }
            [_items addObjectsFromArray:fresh];
            [self trimOldPages];
            [self rebuild];
        });
    });
}
- (void)rebuild {
    while ([_pages count] < [_items count]) {
        YTShortPage *page = [[YTShortPage alloc] initWithFrame:CGRectZero];
        __weak YTShortsView *weakSelf = self;
        [page setRailActions:[NSArray arrayWithObjects:
            (dispatch_block_t)^{ [weakSelf rate:@"like"]; },
            (dispatch_block_t)^{ [weakSelf rate:@"dislike"]; },
            (dispatch_block_t)^{ [weakSelf openComments]; },
            (dispatch_block_t)^{ [weakSelf shareCurrent]; },
            nil]];
        [page setTopActions:[NSArray arrayWithObjects:
            (dispatch_block_t)^{ [YTNav push:[[YTSearchViewController alloc] init]]; },
            (dispatch_block_t)^{ [weakSelf pickQuality]; },
            (dispatch_block_t)^{ [weakSelf shareCurrent]; },
            nil]];
        [_pager addSubview:page];
        [_pages addObject:page];
    }
    for (NSUInteger i = 0; i < [_pages count]; i++) {
        YTShortPage *page = [_pages objectAtIndex:i];
        if (i >= [_items count]) {
            [page setHidden:YES];
            continue;
        }
        [page setHidden:NO];
        [page setItem:[_items objectAtIndex:i]];
    }
    [self setNeedsLayout];
}
#pragma mark Воспроизведение
- (void)showPage:(NSInteger)index {
    if (index == _current || index < 0 || index >= (NSInteger)[_items count]) {
        return;
    }
    if (_current >= 0 && _current < (NSInteger)[_pages count]) {
        [[_pages objectAtIndex:(NSUInteger)_current] showThumbnail];
    }
    _current = index;
    [self freeDistantThumbnails];
    [self playCurrent];
    if ([_items count] - index <= 3) {
        [self loadMore];
    }
}
- (NSArray *)audioTracks {
    NSArray *fromSabr = [YTStreams sabrAudioTracks];
    if ([fromSabr count] > 1) {
        return fromSabr;
    }
    return [YTStreams audioTracksIn:[YTStreams formatsFrom:_playerJson]];
}
- (void)pickQuality {
    if (_settings == nil) {
        _settings = [[YTSettingsSheet alloc] initWithDark:NO];
    }
    _settingsPage = 0;
    [self buildSettings];
    [_settings openIn:self];
}
- (void)openSettingsPage:(NSInteger)page {
    _settingsPage = page;
    [self buildSettings];
}
- (void)buildSettings {
    __weak YTShortsView *weakSelf = self;
    NSMutableArray *rows = [NSMutableArray array];
    if (_settingsPage == 0) {
        [rows addObject:[YTSheetRow section:@"pl_quality"
                                     title:YTLoc(@"Качество")
                                     value:[YTSettings qualityTitle:[YTSettings shortsHeight]]
                                    action:^{ [weakSelf openSettingsPage:1]; }]];
        [rows addObject:[YTSheetRow section:@"pl_speed"
                                     title:YTLoc(@"Скорость воспроизведения")
                                     value:[self rateTitle]
                                    action:^{ [weakSelf openSettingsPage:2]; }]];
        if ([[self audioTracks] count] > 1) {
            [rows addObject:[YTSheetRow section:@"pl_speed"
                                         title:YTLoc(@"Аудиодорожка")
                                         value:nil
                                        action:^{ [weakSelf openSettingsPage:3]; }]];
        }
        [rows addObject:[YTSheetRow section:@"pl_comments"
                                     title:YTLoc(@"Субтитры")
                                     value:nil
                                    action:^{ [weakSelf openSettingsPage:4]; }]];
    } else {
        [rows addObject:[YTSheetRow back:^{ [weakSelf openSettingsPage:0]; }]];
    }
    if (_settingsPage == 1) {
        NSInteger current = [YTSettings shortsHeight];
        for (NSNumber *number in [YTSettings qualityOptions]) {
            NSInteger height = [number integerValue];
            [rows addObject:[YTSheetRow choice:[YTSettings qualityTitle:height]
                                        picked:(height == current)
                                        action:^{ [weakSelf pickHeight:height]; }]];
        }
    }
    if (_settingsPage == 2) {
        NSArray *rates = [NSArray arrayWithObjects:
            [NSNumber numberWithFloat:0.25f], [NSNumber numberWithFloat:0.5f],
            [NSNumber numberWithFloat:0.75f], [NSNumber numberWithFloat:1.0f], nil];
        for (NSNumber *number in rates) {
            float rate = [number floatValue];
            [rows addObject:[YTSheetRow choice:[self titleForRate:rate]
                                        picked:(rate == _rate)
                                        action:^{ [weakSelf pickRate:rate]; }]];
        }
    }
    if (_settingsPage == 3) {
        for (NSDictionary *track in [self audioTracks]) {
            NSString *identifier = [track objectForKey:@"id"];
            BOOL picked = ([_audioTrack length] == 0)
                ? [[track objectForKey:@"default"] boolValue]
                : [identifier isEqualToString:_audioTrack];
            [rows addObject:[YTSheetRow choice:[track objectForKey:@"title"]
                                        picked:picked
                                        action:^{ [weakSelf pickAudioTrack:identifier]; }]];
        }
    }
    if (_settingsPage == 4) {
        [rows addObject:[YTSheetRow choice:YTLoc(@"Пока недоступны") picked:NO action:nil]];
    }
    [_settings setTitle:(_settingsPage == 0 ? nil : [self settingsPageTitle])
                   rows:rows];
}
- (NSString *)settingsPageTitle {
    switch (_settingsPage) {
        case 1:  return YTLoc(@"Качество");
        case 2:  return YTLoc(@"Скорость воспроизведения");
        case 3:  return YTLoc(@"Аудиодорожка");
        case 4:  return YTLoc(@"Субтитры");
        default: return YTLoc(@"Настройки");
    }
}
- (NSString *)titleForRate:(float)rate {
    if (rate == 1.0f) {
        return YTLoc(@"Обычная");
    }
    NSString *number = [NSString stringWithFormat:@"%.2f", rate];
    while ([number hasSuffix:@"0"]) {
        number = [number substringToIndex:[number length] - 1];
    }
    if ([number hasSuffix:@"."]) {
        number = [number substringToIndex:[number length] - 1];
    }
    return [number stringByAppendingString:@"×"];
}
- (NSString *)rateTitle {
    return [self titleForRate:_rate];
}
- (NSString *)trackTitle {
    for (NSDictionary *track in [self audioTracks]) {
        BOOL picked = ([_audioTrack length] == 0)
            ? [[track objectForKey:@"default"] boolValue]
            : [[track objectForKey:@"id"] isEqualToString:_audioTrack];
        if (picked) {
            return [track objectForKey:@"title"];
        }
    }
    return YTLoc(@"По умолчанию");
}
- (void)pickHeight:(NSInteger)height {
    [_settings close];
    if (height == [YTSettings shortsHeight]) {
        return;
    }
    [YTSettings setShortsHeight:height];
    if (height > 0 && [YTStreams isBeyondDevice:height]) {
        NSLog(@"[YouTube/Shorts] Выбрано %ldp — выше меры устройства (%ldp); "
              @"картинка будет отставать от звука",
              (long)height, (long)[YTStreams deviceMaxHeight]);
        [self showNotice:YTLocF(@"%ldp выше меры устройства — картинка будет отставать",
                                (long)height)];
    }
    [self stop];
    [self playCurrent];
}
- (void)showNotice:(NSString *)text {
    if (_notice == nil) {
        _notice = YTLabel(YTFontRegular(13), [UIColor whiteColor], 2);
        [_notice setTextAlignment:NSTextAlignmentCenter];
        [_notice setBackgroundColor:[UIColor colorWithWhite:0 alpha:0.8]];
        [[_notice layer] setCornerRadius:14];
        [_notice setClipsToBounds:YES];
        [_notice setAlpha:0];
        [self addSubview:_notice];
    }
    [_notice setText:text];
    CGRect box = [self bounds];
    CGFloat width = MIN(box.size.width - 48, (CGFloat)280);
    [_notice setFrame:CGRectMake((box.size.width - width) / 2,
                                 box.size.height - 140, width, 44)];
    [self bringSubviewToFront:_notice];
    [UIView animateWithDuration:0.2 animations:^{ [_notice setAlpha:1]; }];
    [self performSelector:@selector(hideNotice) withObject:nil afterDelay:2.4];
}
- (void)hideNotice {
    [UIView animateWithDuration:0.3 animations:^{ [_notice setAlpha:0]; }];
}
- (void)pickAudioTrack:(NSString *)identifier {
    [_settings close];
    if ([identifier isEqualToString:_audioTrack]) {
        return;
    }
    _audioTrack = [identifier copy];
    NSLog(@"[YouTube/Shorts] Озвучка: %@", identifier);
    [self stop];
    [self playCurrent];
}
- (void)pickRate:(float)rate {
    [_settings close];
    _rate = rate;
    if ([_player rate] > 0) {
        [_player setRate:rate];
    }
}
- (void)rate:(NSString *)want {
    if (_current < 0 || _current >= (NSInteger)[_items count]) {
        return;
    }
    YTVideoItem *item = [_items objectAtIndex:(NSUInteger)_current];
    NSString *videoId = item.videoId;
    if ([videoId length] == 0) {
        return;
    }
    if (![YTAuth isSignedIn]) {
        NSLog(@"[YouTube/Shorts] Оценка без входа в аккаунт невозможна");
        return;
    }
    YTShortPage *page = [_pages objectAtIndex:(NSUInteger)_current];
    BOOL liked = [[_ratings objectForKey:videoId] isEqualToString:@"like"];
    BOOL disliked = [[_ratings objectForKey:videoId] isEqualToString:@"dislike"];
    BOOL already = ([want isEqualToString:@"like"] && liked) ||
                   ([want isEqualToString:@"dislike"] && disliked);
    NSString *action = already ? @"none" : want;
    if ([action isEqualToString:@"none"]) {
        [_ratings removeObjectForKey:videoId];
    } else {
        [_ratings setObject:action forKey:videoId];
    }
    [page applyLiked:[action isEqualToString:@"like"]
            disliked:[action isEqualToString:@"dislike"]];
    YTAsync(^{
        BOOL done = [YTApi rate:videoId as:action params:nil];
        if (!done) {
            YTMain(^{
                if (liked) {
                    [_ratings setObject:@"like" forKey:videoId];
                } else if (disliked) {
                    [_ratings setObject:@"dislike" forKey:videoId];
                } else {
                    [_ratings removeObjectForKey:videoId];
                }
                [page applyLiked:liked disliked:disliked];
            });
            return;
        }
        NSDictionary *state = [YTApi watchState:videoId];
        YTMain(^{
            [page applyLikes:[state objectForKey:@"likes"]
                    comments:[state objectForKey:@"comments"]];
            NSNumber *nowLiked = [state objectForKey:@"liked"];
            if (nowLiked != nil) {
                [page applyLiked:[nowLiked boolValue]
                        disliked:[action isEqualToString:@"dislike"]];
            }
        });
    });
}
- (void)openComments {
    if (_current < 0 || _current >= (NSInteger)[_items count]) {
        return;
    }
    YTVideoItem *item = [_items objectAtIndex:(NSUInteger)_current];
    NSString *videoId = item.videoId;
    if ([videoId length] == 0) {
        return;
    }
    if (_commentsSheet == nil) {
        _commentsSheet = [[YTCommentsSheet alloc] initWithFrame:CGRectZero];
        [self addSubview:_commentsSheet];
    }
    [self bringSubviewToFront:_commentsSheet];
    [_commentsSheet setFrame:[self bounds]];
    NSString *token = [_commentTokens objectForKey:videoId];
    if ([token length] > 0) {
        [_commentsSheet openWithToken:token];
        return;
    }
    YTAsync(^{
        NSDictionary *state = [YTApi watchState:videoId];
        YTMain(^{
            NSString *fresh = [state objectForKey:@"commentsToken"];
            if ([fresh length] > 0) {
                [_commentTokens setObject:fresh forKey:videoId];
            }
            [_commentsSheet openWithToken:fresh];
        });
    });
}
- (UIView *)shareAnchor {
    if (_current >= 0 && _current < (NSInteger)[_pages count]) {
        return [[_pages objectAtIndex:(NSUInteger)_current] shareButton];
    }
    return self;
}
- (void)shareCurrent {
    if (_current < 0 || _current >= (NSInteger)[_items count]) {
        return;
    }
    YTVideoItem *item = [_items objectAtIndex:(NSUInteger)_current];
    if ([item.videoId length] == 0) {
        return;
    }
    NSString *link = [@"https://youtube.com/shorts/" stringByAppendingString:item.videoId];
    Class controller = NSClassFromString(@"UIActivityViewController");
    if (controller != nil) {
        id activity = [[controller alloc]
            initWithActivityItems:[NSArray arrayWithObject:[NSURL URLWithString:link]]
            applicationActivities:nil];
        UIViewController *root =
            [[[UIApplication sharedApplication] keyWindow] rootViewController];
        [YTShare presentSheet:activity from:[self shareAnchor] in:root];
        return;
    }
    [[UIPasteboard generalPasteboard] setString:link];
}
- (void)showAddressWarning {
    if (_warnedAboutAddress) {
        return;
    }
    _warnedAboutAddress = YES;
    UIAlertView *alert = [[UIAlertView alloc]
        initWithTitle:YTLoc(@"Раздача отказывает")
              message:YTLoc(@"YouTube привязывает ссылку на видео к адресу, "
                            @"с которого её выдали, а наш адрес меняется от "
                            @"запроса к запросу. Смените сервер VPN или "
                            @"отключите его — и попробуйте снова.")
             delegate:nil
    cancelButtonTitle:YTLoc(@"Понятно")
    otherButtonTitles:nil];
    [alert show];
}
- (void)showBotGateWarning {
    if (_warnedAboutGate) {
        return;
    }
    _warnedAboutGate = YES;
    BOOL web = [YTWebAuth isSignedIn];
    _gateAlert = [[UIAlertView alloc]
        initWithTitle:YTLoc(@"YouTube просит подтвердить, что вы не робот")
              message:web
                  ? YTLoc(@"Пройдите проверку — после неё ролик откроется.")
                  : YTLoc(@"Проверке мало входа по QR-коду: нужен ещё вход "
                          @"в браузере. Его же можно выполнить в настройках "
                          @"приложения, строка «Вход в браузере».")
             delegate:self
    cancelButtonTitle:YTLoc(@"Отмена")
    otherButtonTitles:web ? YTLoc(@"Пройти проверку") : YTLoc(@"Войти в браузере"), nil];
    [_gateAlert show];
}
- (void)alertView:(UIAlertView *)alert clickedButtonAtIndex:(NSInteger)index {
    if (index == [alert cancelButtonIndex]) {
        return;
    }
    NSString *videoId = nil;
    if (_current >= 0 && _current < (NSInteger)[_items count]) {
        videoId = [(YTVideoItem *)[_items objectAtIndex:(NSUInteger)_current] videoId];
    }
    __weak YTShortsView *weakSelf = self;
    dispatch_block_t done = ^{ [weakSelf playCurrent]; };
    YTChallengeViewController *screen = [YTWebAuth isSignedIn]
        ? [[YTChallengeViewController alloc] initWithVideoId:videoId done:done]
        : [[YTChallengeViewController alloc] initForLoginWithDone:done];
    [YTNav push:screen];
}
- (void)trimOldPages {
    const NSInteger keepBehind = 8;
    const NSInteger limit = 24;
    if ((NSInteger)[_items count] <= limit || _current <= keepBehind) {
        return;
    }
    if ([_pager isDragging] || [_pager isDecelerating]) {
        return;
    }
    NSInteger drop = _current - keepBehind;
    if (drop <= 0) {
        return;
    }
    for (NSInteger i = 0; i < drop && [_pages count] > 0; i++) {
        YTShortPage *page = [_pages objectAtIndex:0];
        [page dropThumbnail];
        [page removeFromSuperview];
        [_pages removeObjectAtIndex:0];
        [_items removeObjectAtIndex:0];
    }
    _current -= drop;
    NSLog(@"[YouTube/Shorts] Выброшено страниц сзади: %ld, осталось %lu",
          (long)drop, (unsigned long)[_items count]);
    CGFloat height = [_pager bounds].size.height;
    if (height > 0) {
        [_pager setContentOffset:CGPointMake(0, height * _current) animated:NO];
    }
}
- (void)releaseHeavy {
    for (NSUInteger i = 0; i < [_pages count]; i++) {
        if ((NSInteger)i != _current) {
            [[_pages objectAtIndex:i] dropThumbnail];
        }
    }
    NSLog(@"[YouTube/Shorts] Память: отданы кадры %lu страниц",
          (unsigned long)([_pages count] > 0 ? [_pages count] - 1 : 0));
}
- (void)freeDistantThumbnails {
    for (NSUInteger i = 0; i < [_pages count]; i++) {
        YTShortPage *page = [_pages objectAtIndex:i];
        if (labs((long)i - (long)_current) <= 2) {
            [page restoreThumbnailIfNeeded];
        } else {
            [page dropThumbnail];
        }
    }
}
- (void)playCurrent {
    if (_current < 0 || _current >= (NSInteger)[_items count]) {
        return;
    }
    [self stop];
    YTShortPage *page = [_pages objectAtIndex:(NSUInteger)_current];
    YTVideoItem *item = [_items objectAtIndex:(NSUInteger)_current];
    [page setBusy:YES];
    NSInteger generation = [_generation current];
    NSString *videoId = item.videoId;
    _stuckWatch++;
    NSInteger watch = _stuckWatch;
    double delay = 12.0 * NSEC_PER_SEC;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)delay),
                   dispatch_get_main_queue(), ^{
        if (watch != _stuckWatch || ![_generation isCurrent:generation]) {
            return;
        }
        if (_current < 0 || _current >= (NSInteger)[_pages count]
            || [_pages objectAtIndex:(NSUInteger)_current] != page
            || ![page isBusy]) {
            return;
        }
        NSLog(@"[YouTube/Shorts] %@: загрузка молчит двенадцать секунд — "
              @"пробуем заново", videoId);
        [self playCurrent];
    });
    YTAsync(^{
        NSDictionary *playback = [YTApi shortsPlayback:videoId];
        if (![_generation isCurrent:generation]) {
            return;
        }
        NSDictionary *response = [playback objectForKey:@"player"];
        NSString *remote = [playback objectForKey:@"url"];
        NSString *local = nil;
        if (response != nil) {
            NSInteger wanted = [YTSettings shortsHeight];
            if (wanted <= 0) {
                wanted = [YTSettings preferredHeight];
            }
            NSInteger cap = (wanted > 0) ? wanted : [YTStreams deviceMaxHeight];
            BOOL wantsSabr = ([YTSettings delivery] == YTDeliverySabr);
            BOOL sabrOffered =
                [YTJson textIn:[YTJson objectIn:response key:@"streamingData"]
                           key:@"serverAbrStreamingUrl"] != nil;
            _playerJson = response;
            NSArray *formats = [YTStreams formatsFrom:response];
            if ([formats count] > 0 && !(wantsSabr && sabrOffered)) {
                YTFormat *video = [YTStreams chooseVideo:formats maxHeight:cap];
                YTFormat *audio = [YTStreams chooseAudio:formats
                                          preferredTrack:_audioTrack];
                if (video != nil) {
                    if (![_generation isCurrent:generation]) {
                        return;
                    }
                    local = [[YTHlsProxy shared] openWithVideo:video audio:audio];
                    if ([local length] > 0) {
                        NSLog(@"[YouTube/Shorts] %@: играем готовыми дорожками (%ldp)",
                              videoId, (long)[video qualityTier]);
                    }
                }
            }
            YTSabr *sabr = ([local length] > 0 || !sabrOffered)
                ? nil
                : [YTStreams sabrFor:response
                           maxHeight:cap
                          audioTrack:_audioTrack];
            if (![_generation isCurrent:generation]) {
                return;
            }
            if (sabr != nil) {
                local = [[YTHlsProxy shared] openWithSabr:sabr];
            }
            if ([local length] > 0 && ![[YTHlsProxy shared] hasAudio] &&
                [remote length] > 0) {
                NSLog(@"[YouTube\\Shorts] Подача без звука — берём склеенный поток");
                [[YTHlsProxy shared] close];
                local = nil;
            }
        }
        if ([local length] == 0 && [remote length] > 0) {
            if (![_generation isCurrent:generation]) {
                return;
            }
            local = [[YTHlsProxy shared] relayUrl:remote
                                         duration:[YTStreams lengthIn:response]];
        }
        YTMain(^{
            if (![_generation isCurrent:generation] || _current < 0) {
                return;
            }
            if ([_pages objectAtIndex:(NSUInteger)_current] != page) {
                return;
            }
            [page setBusy:NO];
            if ([local length] == 0) {
                NSLog(@"[YouTube/Shorts] %@: потока нет", videoId);
                if ([[YTHlsProxy shared] refusedByAddress]) {
                    if (_refusalRetries < 3) {
                        _refusalRetries++;
                        NSLog(@"[YouTube/Shorts] Берём ссылку заново: адрес "
                              @"сменился (попытка %ld из 3)", (long)_refusalRetries);
                        [self playCurrent];
                        return;
                    }
                    [self showAddressWarning];
                    return;
                }
                if ([[playback objectForKey:@"botGate"] boolValue]) {
                    [self showBotGateWarning];
                }
                return;
            }
            _refusalRetries = 0;
            [page applyTitle:[playback objectForKey:@"title"]
                     channel:[playback objectForKey:@"channelTitle"]];
            [page applyLikes:nil comments:nil];
            [page applyDislikes:nil];
            _player = [AVPlayer playerWithURL:[NSURL URLWithString:local]];
            _playerLayer = [AVPlayerLayer playerLayerWithPlayer:_player];
            [_playerLayer setVideoGravity:AVLayerVideoGravityResizeAspect];
            [page attachLayer:_playerLayer];
            [[NSNotificationCenter defaultCenter]
                addObserver:self
                   selector:@selector(repeat)
                       name:AVPlayerItemDidPlayToEndTimeNotification
                     object:[_player currentItem]];
            __block __typeof__(self) weak = self;
            _timeObserver = [_player addPeriodicTimeObserverForInterval:
                                 CMTimeMakeWithSeconds(0.25, 600)
                                                                  queue:NULL
                                                             usingBlock:^(CMTime time) {
                [weak refreshProgress];
            }];
            if (_rate > 0 && _rate != 1.0f) {
                [_player setRate:_rate];
            } else {
                [_player play];
            }
            [self startStallWatch];
            if (response != nil) {
                YTAsync(^{ [YTApi reportWatched:response position:0]; });
            }
            [self loadDetailsFor:videoId
                            page:page
                        playback:playback
                      generation:generation];
        });
    });
}
- (void)loadDetailsFor:(NSString *)videoId
                  page:(YTShortPage *)page
              playback:(NSDictionary *)playback
            generation:(NSInteger)generation {
    if ([YTSettings showsDislikes]) {
        YTAsync(^{
            NSNumber *count = [YTDislikes countFor:videoId];
            YTMain(^{
                if (count == nil || ![_generation isCurrent:generation]) {
                    return;
                }
                [page applyDislikes:YTCompactCount([count longLongValue])];
            });
        });
    }
    YTAsync(^{
        NSDictionary *details = [YTApi shortsDetails:videoId known:playback];
        YTMain(^{
            if (![_generation isCurrent:generation]) {
                return;
            }
            [page applyLikes:[details objectForKey:@"likes"]
                    comments:[details objectForKey:@"comments"]];
            [page applyAvatar:[details objectForKey:@"channelThumbnail"]];
            [page applyTitle:[details objectForKey:@"title"]
                     channel:[details objectForKey:@"channelTitle"]];
            if ([_ratings objectForKey:videoId] == nil) {
                NSNumber *wasLiked = [details objectForKey:@"liked"];
                if ([wasLiked boolValue]) {
                    [_ratings setObject:@"like" forKey:videoId];
                }
                [page applyLiked:[wasLiked boolValue] disliked:NO];
            }
            NSString *comments = [details objectForKey:@"commentsToken"];
            if ([comments length] > 0) {
                [_commentTokens setObject:comments forKey:videoId];
            }
        });
    });
}
- (void)repeat {
    if (![NSThread isMainThread]) {
        YTMain(^{ [self repeat]; });
        return;
    }
    if (_current + 1 >= (NSInteger)[_items count]) {
        [self loadMore];
    }
    if ([YTSettings autoplayNextShort] &&
        _current + 1 < (NSInteger)[_items count]) {
        CGFloat height = [_pager bounds].size.height;
        if (height > 0) {
            [_pager setContentOffset:CGPointMake(0, height * (_current + 1))
                            animated:YES];
            [self showPage:_current + 1];
            return;
        }
    }
    [_player seekToTime:kCMTimeZero];
    if (_rate > 0 && _rate != 1.0f) {
        [_player setRate:_rate];
    } else {
        [_player play];
    }
}
#pragma mark Прокрутка
- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    CGFloat height = [_pager bounds].size.height;
    if (height <= 0) {
        return;
    }
    [self showPage:(NSInteger)round([_pager contentOffset].y / height)];
}
- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (!decelerate) {
        [self scrollViewDidEndDecelerating:scrollView];
    }
}
#pragma mark Раскладка
- (void)applyTheme {
    [self setBackgroundColor:YTColor(0x0F0F0F)];
}
- (void)layoutSubviews {
    CGRect box = [self bounds];
    [_pager setFrame:box];
    [_status setFrame:box];
    for (NSUInteger i = 0; i < [_pages count]; i++) {
        [[_pages objectAtIndex:i] setFrame:CGRectMake(0, box.size.height * i,
                                                      box.size.width, box.size.height)];
    }
    [_pager setContentSize:CGSizeMake(box.size.width, box.size.height * [_items count])];
    if (_current < 0 || [_pager isDragging] || [_pager isDecelerating]) {
        return;
    }
    CGFloat place = box.size.height * _current;
    if (fabs([_pager contentOffset].y - place) > 0.5) {
        [_pager setContentOffset:CGPointMake(0, place) animated:NO];
    }
}
@end
@implementation YTShortsScreen {
    YTShortsView *_feed;
    YTVideoItem *_item;
    UIButton *_back;
    BOOL _started;
}
- (id)initWithItem:(YTVideoItem *)item {
    self = [super init];
    if (self != nil) {
        _item = item;
    }
    return self;
}
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation {
    return (orientation == UIInterfaceOrientationPortrait) ||
           (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad);
}
- (void)loadView {
    YTUseFullScreenLayout(self);
    [super loadView];
    [[self view] setBackgroundColor:[UIColor blackColor]];
    _feed = [[YTShortsView alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_feed];
    _back = [UIButton buttonWithType:UIButtonTypeCustom];
    [[_back titleLabel] setFont:YTFontRegular(28)];
    [_back setTitle:@"‹" forState:UIControlStateNormal];
    [_back setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_back addTarget:self action:@selector(goBack) forControlEvents:UIControlEventTouchUpInside];
    [[self view] addSubview:_back];
}
- (void)goBack {
    [YTNav pop];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_started) {
        [_feed activate];
        return;
    }
    _started = YES;
    [_feed startWithItem:_item];
}
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_feed deactivate];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect box = [[self view] bounds];
    [_feed setFrame:box];
    [_back setFrame:CGRectMake(4, YTStatusBarHeight() + 4, 44, 44)];
}
@end
