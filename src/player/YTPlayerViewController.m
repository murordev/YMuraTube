#import "YTPlayerViewController.h"
#import "YTStrings.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "YTApi.h"
#import "YTDownloads.h"
#import "YTFeedViews.h"
#import "YTHlsProxy.h"
#import "YTImageLoader.h"
#import "YTMemoryCensus.h"
#import "YTJson.h"
#import "YTMetrics.h"
#import "YTRoundedImageView.h"
#import "YTSettings.h"
#import "YTPlayerJs.h"
#import "YTMiniPlayer.h"
#import "YTNSig.h"
#import "YTNowPlaying.h"
#import "YTAuth.h"
#import "YTDislikes.h"
#import "YTSabr.h"
#import "YTSponsorBlock.h"
#import "YTStoryboard.h"
#import "YTStreams.h"
#import "YTPlaybackStats.h"
#import "YTStatsPanel.h"
#import "YTSubtitles.h"
#import "YTWebAuth.h"
#import "YTSkin.h"
#import "YTTheme.h"
#import "YTSettingsSheet.h"
#import "YTSimpleScreens.h"
#import "YTUtil.h"
#import "YTVideoItem.h"
static const NSTimeInterval YTControlsTimeout = 3.5;
static const NSTimeInterval YTSeekPatience = 30.0;
static const CGFloat YTStageButton = 40;      
static const CGFloat YTStageIcon = 20;        
static const CGFloat YTStageCenter = 80;      
static const CGFloat YTStageCenterIcon = 48;  
static const CGFloat YTStageMargin = 8;       
static const CGFloat YTBottomPanel = 80;      
static const CGFloat YTBottomRow = 40;        
static const CGFloat YTTrackHeight = 4;       
static const CGFloat YTThumbSide = 16;        
static const CGFloat YTPageMargin = 16;
@interface YTRoomyButton : UIButton {
    UIEdgeInsets _slack;
}
- (void)setSlack:(UIEdgeInsets)slack;
@end
@implementation YTRoomyButton
- (void)setSlack:(UIEdgeInsets)slack {
    _slack = slack;
}
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    CGRect box = UIEdgeInsetsInsetRect([self bounds],
                                       UIEdgeInsetsMake(-_slack.top, -_slack.left,
                                                        -_slack.bottom, -_slack.right));
    return CGRectContainsPoint(box, point);
}
@end
@interface YTPlayerViewController () <UIGestureRecognizerDelegate,
                                     UIActionSheetDelegate, UIAlertViewDelegate,
                                     UIScrollViewDelegate>
@end
@interface YTPlayerViewController ()
@property (nonatomic, assign) NSTimeInterval resumeAt;
@end
@implementation YTPlayerViewController {
    NSString *_videoId;
    NSString *_titleText;
    NSString *_playlistId;
    UIScrollView *_page;
    UIView *_stage;
    UIView *_videoHost;
    AVPlayer *_player;
    AVPlayerLayer *_playerLayer;
    AVPlayerItem *_observedItem;
    UIView *_overlay;
    YTStatsPanel *_stats;
    UILabel *_fullscreenTitle;
    UILabel *_fullscreenAuthor;
    UIButton *_minimize;
    UIButton *_settings;
    UIButton *_playPause;
    YTRoomyButton *_rewind;
    YTRoomyButton *_forward;
    UILabel *_rewindMark;
    UILabel *_forwardMark;
    UIImageView *_scrim;
    YTPillView *_timePill;
    UILabel *_time;
    YTRoomyButton *_fullscreen;
    UIImageView *_track;
    UIImageView *_trackFill;
    UIImageView *_thumb;
    YTLoadingRing *_busy;
    UILabel *_title;
    YTRoundedImageView *_channelAvatar;
    UILabel *_channelName;
    UILabel *_channelSubs;
    YTPillView *_subscribeFill;
    UILabel *_subscribeLabel;
    YTTappableView *_subscribeTouch;
    UIImageView *_bellIcon;
    UIImageView *_bellChevron;
    YTSettingsSheet *_bell;
    NSInteger _notifications;
    UIScrollView *_actionScroll;
    YTPillView *_votePill;
    UIImageView *_likeIcon;
    UILabel *_likeCount;
    UIView *_voteSeparator;
    UIImageView *_dislikeIcon;
    UILabel *_dislikeCount;
    YTPillView *_sharePill;
    YTTappableView *_likeTouch;
    YTTappableView *_dislikeTouch;
    YTTappableView *_shareTouch;
    UIImageView *_shareIcon;
    UILabel *_shareLabel;
    YTPillView *_downloadPill;
    YTTappableView *_downloadTouch;
    UIImageView *_downloadIcon;
    UILabel *_downloadLabel;
    YTPillView *_savePill;
    YTTappableView *_saveTouch;
    UIImageView *_saveIcon;
    UILabel *_saveLabel;
    BOOL _savedSomewhere;
    YTSettingsSheet *_saveSheet;
    NSArray *_saveStates;
    NSDictionary *_details;
    UIAlertView *_removeAlert;
    YTSettingsSheet *_downloadSheet;
    NSArray *_downloadRowHeights;
    NSMutableSet *_downloadRowsDone;
    NSInteger _removeHeight;
    NSArray *_knownHeights;
    BOOL _askingHeights;
    YTTappableView *_commentsTouch;
    YTPillView *_commentsCard;
    UILabel *_commentsTitle;
    YTRoundedImageView *_commentAvatar;
    UILabel *_commentAuthor;
    UILabel *_commentTime;
    UILabel *_commentText;
    UILabel *_status;
    UIButton *_challenge;
    UILabel *_gateLabel;
    YTPillView *_chapterCard;
    YTTappableView *_chapterHeader;
    UILabel *_chapterTitle;
    UILabel *_chapterNow;
    UIImageView *_chapterChevron;
    NSMutableArray *_chapterRows;
    BOOL _chaptersCollapsed;
    YTPillView *_queueCard;
    YTTappableView *_queueHeader;
    UILabel *_queueTitle;
    UILabel *_queuePosition;
    UIImageView *_queueChevron;
    NSArray *_queue;
    NSMutableArray *_queueRows;
    BOOL _queueCollapsed;
    BOOL _split;
    UIScrollView *_side;
    UIView *_columnDivider;
    UILabel *_relatedTitle;
    NSArray *_related;
    NSMutableArray *_relatedCards;
    YTSettingsSheet *_menu;
    NSArray *_heights;
    YTCommentsSheet *_commentsSheet;
    NSArray *_formats;
    NSInteger _pickedHeight;
    NSString *_commentsToken;
    NSString *_chatToken;
    NSMutableArray *_chatItems;
    NSArray *_chatFilters;
    NSTimer *_chatTimer;
    NSDictionary *_commentsPage;
    NSArray *_subtitleTracks;
    YTSubtitleTrack *_subtitleTrack;
    NSArray *_subtitleCues;
    UILabel *_subtitleLabel;
    NSArray *_sponsorSegments;
    BOOL _sponsorMarksLogged;
    NSTimeInterval _lastSkippedTo;
    YTStoryboard *_storyboard;
    NSMutableDictionary *_sheets;
    UIView *_previewBox;
    UIImageView *_previewImage;
    UILabel *_previewTime;
    NSArray *_chapters;
    NSMutableArray *_marks;
    id _timeObserver;
    NSTimer *_hideTimer;
    NSTimer *_stallTimer;
    NSTimeInterval _stallSeen;
    NSTimeInterval _stalledFor;
    BOOL _stalled;
    NSString *_streamUrl;
    NSInteger _stepDowns;
    BOOL _fullscreenMode;
    BOOL _columnReleased;
    NSMutableArray *_columnRestoring;
    NSMutableArray *_queueThumbs;
    NSMutableIndexSet *_queueThumbsShown;
    BOOL _controlsVisible;
    BOOL _seeking;
    BOOL _awaitingSeek;
    BOOL _seekWasPlaying;
    NSInteger _seekToken;
    BOOL _sabrFellBack;
    UIBackgroundTaskIdentifier _backgroundTask;
    NSTimeInterval _seekTarget;
    NSInteger _refusalRetries;
    BOOL _finished;
    BOOL _meantToPlay;
    BOOL _watchReported;
    NSDictionary *_trackingJson;
    NSTimeInterval _watchSegmentFrom;
    NSTimeInterval _watchSegmentAt;
    NSInteger _watchPings;
    NSTimer *_watchTimer;
    BOOL _watchClosed;
    NSTimeInterval _pendingNotedAt;
    YTTappableView *_channelTouch;
    YTTappableView *_titleTouch;
    YTSettingsSheet *_descriptionSheet;
    NSString *_descriptionText;
    NSString *_viewsText;
    NSString *_publishedText;
    NSInteger _readyHeight;
    BOOL _minimising;
    BOOL _adopted;
    BOOL _playingAdopted;
    BOOL _observingStatus;
    BOOL _surfaceDetached;
    NSTimeInterval _surfaceReturn;
    UIPanGestureRecognizer *_edgeBack;
    UIPanGestureRecognizer *_collapseDrag;
    UIPinchGestureRecognizer *_zoom;
    BOOL _zoomUsed;
    BOOL _fillsScreen;
    CGFloat _zoomScale;
    CGPoint _zoomShift;
    CGFloat _zoomFrom;
    CGPoint _zoomAnchor;
    BOOL _pageScrollHeld;
    YTGeneration *_loadGeneration;
    NSTimeInterval _broadcastAt;
    NSString *_broadcastSaid;
    NSTimeInterval _broadcastTriedAt;
    NSTimer *_broadcastWatch;
    BOOL _broadcastResuming;
    NSTimeInterval _broadcastEvery;
    NSTimeInterval _broadcastCheckedAt;
    BOOL _broadcastChecking;
    BOOL _liveStallNoted;
    NSTimeInterval _liveHardRestartAt;
    BOOL _reloadStreamOnly;
    NSTimeInterval _healthSaidAt;
    NSTimeInterval _statsSaidAt;
    long long _statsBytes;
    NSTimeInterval _feedRenewAt;
    BOOL _feedRenewing;
    double _healthBuffer;
    NSInteger _healthFalls;
    NSString *_channelId;
    BOOL _subscribed;
    BOOL _liked;
    BOOL _disliked;
    NSDictionary *_rateParams;
    UILabel *_notice;
    NSTimeInterval _duration;
    NSInteger _maxHeight;
    NSDictionary *_playerJson;
    NSString *_audioTrack;
    BOOL _askedAudioTrack;
    NSInteger _menuPage;
    float _rate;
}
- (id)initWithVideoId:(NSString *)videoId title:(NSString *)title {
    return [self initWithVideoId:videoId title:title playlist:nil];
}
- (id)initWithVideoId:(NSString *)videoId
                title:(NSString *)title
             playlist:(NSString *)playlistId {
    self = [super init];
    if (self != nil) {
        _videoId = [videoId copy];
        _titleText = [title copy];
        _playlistId = [playlistId copy];
        _maxHeight = [YTStreams deviceMaxHeight];
        _backgroundTask = UIBackgroundTaskInvalid;
        _rate = 1.0f;
        NSInteger preferred = [YTSettings preferredHeight];
        if (preferred > 0) {
            _maxHeight = preferred;
            _pickedHeight = preferred;
        }
        _loadGeneration = [[YTGeneration alloc] init];
        if ([YTMiniPlayer isActive]) {
            if ([[YTMiniPlayer videoId] isEqualToString:videoId]) {
                _adopted = YES;
            } else {
                NSLog(@"[YouTube/Мини] Открыт другой ролик — закрываем окно");
                [YTMiniPlayer close];
            }
        }
        _relatedCards = [NSMutableArray array];
        _queueRows = [NSMutableArray array];
        _chapterRows = [NSMutableArray array];
        _chaptersCollapsed = YES;
    }
    return self;
}
#pragma mark Ориентация
- (BOOL)allowsLandscape {
    if (_fullscreenMode || UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        return YES;
    }
    return [YTSettings autoFullscreenInLandscape];
}
- (BOOL)shouldAutorotateToInterfaceOrientation:(UIInterfaceOrientation)orientation {
    if (orientation == UIInterfaceOrientationPortrait) {
        return YES;
    }
    if (orientation == UIInterfaceOrientationPortraitUpsideDown) {
        return UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad;
    }
    return [self allowsLandscape];
}
- (BOOL)shouldAutorotate {
    return YES;
}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    if ([self allowsLandscape]) {
        return UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad
            ? UIInterfaceOrientationMaskAll
            : UIInterfaceOrientationMaskAllButUpsideDown;
    }
    return UIInterfaceOrientationMaskPortrait;
}
#pragma mark Построение
- (void)loadView {
    YTUseFullScreenLayout(self);
    [super loadView];
    [[self view] setBackgroundColor:[YTTheme background]];
    _page = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_page setBackgroundColor:[YTTheme background]];
    [_page setDelegate:self];
    [[self view] addSubview:_page];
    [self buildStage];
    [self buildDetails];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(enteredBackground)
                                                 name:UIApplicationDidEnterBackgroundNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(enteredForeground)
                                                 name:UIApplicationWillEnterForegroundNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(enteredForeground)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(sabrLost)
                                                 name:YTSabrLostNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(sabrRefusedPick)
                                                 name:YTSabrPinRefusedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(releaseColumnImages)
                                                 name:YTReleaseHeavyNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(memoryCensus:)
                                                 name:YTMemoryCensusNotification
                                               object:nil];
#ifndef YT_NO_LOG
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(debugScroll:)
                                                 name:@"YTDebugScroll"
                                               object:nil];
#endif
    [self adoptFromMini];
    [self load];
}
- (void)adoptFromMini {
    if (!_adopted) {
        return;
    }
    _adopted = NO;
    AVPlayer *player = [YTMiniPlayer adoptPlayer];
    AVPlayerLayer *layer = [YTMiniPlayer adoptLayer];
    if (player == nil) {
        return;
    }
    _player = player;
    _playerLayer = layer;
    _playingAdopted = YES;
    if (_playerLayer == nil) {
        _playerLayer = [AVPlayerLayer playerLayerWithPlayer:player];
    }
    [_playerLayer setVideoGravity:[self videoGravity]];
    [_playerLayer setFrame:[_videoHost bounds]];
    [[_videoHost layer] addSublayer:_playerLayer];
    __weak YTPlayerViewController *weakSelf = self;
    _timeObserver = [_player addPeriodicTimeObserverForInterval:CMTimeMake(1, 2)
                                                          queue:dispatch_get_main_queue()
                                                     usingBlock:^(CMTime time) {
        [weakSelf tick];
    }];
    _observedItem = [_player currentItem];
    _observingStatus = NO;
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(playbackFinished)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:_observedItem];
    _duration = [[YTHlsProxy shared] duration];
    if (_duration <= 0) {
        CMTime known = [[_player currentItem] duration];
        if (CMTIME_IS_NUMERIC(known)) {
            _duration = CMTimeGetSeconds(known);
        }
    }
    [_playPause setImage:YTDarkIcon([_player rate] > 0 ? @"pl_pause" : @"pl_play")
                forState:UIControlStateNormal];
    [_busy stop];
    [self updateProgress];
    [self startStallWatch];
    NSLog(@"[YouTube/Плеер] Ролик принят обратно у мини-окна");
}
- (YTRoomyButton *)stageButton:(NSString *)icon side:(CGFloat)side action:(SEL)action {
    YTRoomyButton *button = [YTRoomyButton buttonWithType:UIButtonTypeCustom];
    [button setImage:YTDarkIcon(icon) forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [button setBackgroundColor:[UIColor colorWithWhite:0 alpha:0.4]];
    [button setAlpha:0.8];
    [[button layer] setCornerRadius:side / 2];
    [[button imageView] setContentMode:UIViewContentModeScaleAspectFit];
    [_overlay addSubview:button];
    return button;
}
- (UILabel *)stageMark:(NSString *)number on:(UIButton *)button {
    UILabel *mark = YTLabel(YTFontSemiBold(9), [UIColor whiteColor], 1);
    [mark setText:number];
    [mark setTextAlignment:NSTextAlignmentCenter];
    [mark setUserInteractionEnabled:NO];
    [button addSubview:mark];
    return mark;
}
- (void)rewindTapped {
    [self skipBy:-5];
    [self showControls];
}
- (void)forwardTapped {
    [self skipBy:15];
    [self showControls];
}
- (void)buildStage {
    _stage = [[UIView alloc] initWithFrame:CGRectZero];
    [_stage setBackgroundColor:YTColor(0x0F0F0F)];
    [[self view] addSubview:_stage];
    _videoHost = [[UIView alloc] initWithFrame:CGRectZero];
    [_videoHost setBackgroundColor:YTColor(0x0F0F0F)];
    [_stage addSubview:_videoHost];
    _busy = [[YTLoadingRing alloc] initWithFrame:CGRectMake(0, 0, 56, 56)];
    [_stage addSubview:_busy];
    [_busy start];
    _overlay = [[UIView alloc] initWithFrame:CGRectZero];
    [_stage addSubview:_overlay];
    _stats = [[YTStatsPanel alloc] initWithFrame:CGRectZero];
    [_stats setHidden:YES];
    [_stage addSubview:_stats];
    __weak YTPlayerViewController *weakForStats = self;
    [_stats setOnClose:^{ [weakForStats toggleStats]; }];
    [_stats setSource:^YTStatsSnapshot *{
        YTPlayerViewController *strong = weakForStats;
        if (strong == nil) {
            return nil;
        }
        YTStatsSnapshot *snapshot = [[YTStatsSnapshot alloc] init];
        snapshot.player = strong->_player;
        snapshot.playerJson = strong->_playerJson;
        snapshot.sabr = strong->_sabrFellBack ? nil : [YTStreams lastSabr];
        snapshot.videoId = strong->_videoId;
        snapshot.heights = strong->_heights;
        snapshot.viewport = [strong->_videoHost bounds].size;
        snapshot.rate = strong->_rate;
        return snapshot;
    }];
    [_overlay setBackgroundColor:[UIColor clearColor]];
    _fullscreenTitle = YTLabel(YTFontSemiBold(16), [UIColor whiteColor], 1);
    [_fullscreenTitle setHidden:YES];
    [_overlay addSubview:_fullscreenTitle];
    _fullscreenAuthor = YTLabel(YTFontRegular(13), YTColor(0xDDDDDD), 1);
    [_fullscreenAuthor setHidden:YES];
    [_overlay addSubview:_fullscreenAuthor];
    _minimize = [self stageButton:@"pl_collapse"
                             side:YTStageButton
                           action:@selector(collapseTapped)];
    _settings = [self stageButton:@"pl_settings"
                             side:YTStageButton
                           action:@selector(settingsTapped)];
    _rewind = [self stageButton:@"pl_back"
                           side:YTStageButton
                         action:@selector(rewindTapped)];
    _rewindMark = [self stageMark:@"5" on:_rewind];
    [_rewind setSlack:UIEdgeInsetsMake(12, 12, 12, 12)];
    _playPause = [self stageButton:@"pl_play"
                              side:YTStageCenter
                            action:@selector(playPauseTapped)];
    _forward = [self stageButton:@"pl_skip"
                            side:YTStageButton
                          action:@selector(forwardTapped)];
    _forwardMark = [self stageMark:@"15" on:_forward];
    [_forward setSlack:UIEdgeInsetsMake(12, 12, 12, 12)];
    _previewBox = [[UIView alloc] initWithFrame:CGRectZero];
    [_previewBox setBackgroundColor:[UIColor blackColor]];
    [_previewBox setClipsToBounds:YES];
    [_previewBox setHidden:YES];
    [_previewBox setUserInteractionEnabled:NO];
    [[_previewBox layer] setBorderWidth:1];
    [[_previewBox layer] setBorderColor:[[UIColor whiteColor] CGColor]];
    [_overlay addSubview:_previewBox];
    _previewImage = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_previewBox addSubview:_previewImage];
    _previewTime = YTLabel(YTFontSemiBold(12), [UIColor whiteColor], 1);
    [_previewTime setTextAlignment:NSTextAlignmentCenter];
    [_previewTime setBackgroundColor:[UIColor colorWithWhite:0 alpha:0.6f]];
    [_previewTime setHidden:YES];
    [_overlay addSubview:_previewTime];
    _scrim = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_scrim setImage:YTDarkIcon(@"pl_scrim")];
    [_scrim setContentMode:UIViewContentModeScaleToFill];
    [_scrim setUserInteractionEnabled:NO];
    [_overlay addSubview:_scrim];
    _timePill = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_timePill setFillColor:[UIColor colorWithWhite:0 alpha:0.5]];
    [_timePill setCornerRadius:15];
    [_overlay addSubview:_timePill];
    _time = YTLabel(YTFontSemiBold(14), [UIColor whiteColor], 1);
    [_time setTextAlignment:NSTextAlignmentCenter];
    [_time setText:@"0:00 / 0:00"];
    [_overlay addSubview:_time];
    _fullscreen = [self stageButton:@"pl_fullscreen"
                               side:YTStageButton
                             action:@selector(fullscreenTapped)];
    [_fullscreen setSlack:UIEdgeInsetsMake(14, 14, 2, 14)];
    _track = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_track setBackgroundColor:YTColor(0x666666)];
    [[_track layer] setCornerRadius:YTTrackHeight / 2];
    [_overlay addSubview:_track];
    _trackFill = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_trackFill setBackgroundColor:YTColor(0xFF0033)];
    [[_trackFill layer] setCornerRadius:YTTrackHeight / 2];
    [_overlay addSubview:_trackFill];
    _thumb = [[UIImageView alloc] initWithFrame:
        CGRectMake(0, 0, YTThumbSide, YTThumbSide)];
    [_thumb setBackgroundColor:YTColor(0xFF0033)];
    [[_thumb layer] setCornerRadius:YTThumbSide / 2];
    [_overlay addSubview:_thumb];
    [YTSkin dressTrack:_track fill:_trackFill knob:_thumb];
    UITapGestureRecognizer *single =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(stageTapped)];
    [single setDelegate:self];
    [_stage addGestureRecognizer:single];
    UIPanGestureRecognizer *scrub =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(scrubbed:)];
    [scrub setDelegate:self];
    [scrub setMaximumNumberOfTouches:1];
    [_overlay addGestureRecognizer:scrub];
    UIPanGestureRecognizer *drag =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(collapseDragged:)];
    [drag setDelegate:self];
    [drag setMaximumNumberOfTouches:1];
    [_stage addGestureRecognizer:drag];
    _collapseDrag = drag;
    UIPinchGestureRecognizer *zoom =
        [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(zoomed:)];
    [zoom setDelegate:self];
    [_stage addGestureRecognizer:zoom];
    _zoom = zoom;
    _subtitleLabel = YTLabel(YTFontSemiBold(15), [UIColor whiteColor], 3);
    [_subtitleLabel setTextAlignment:NSTextAlignmentCenter];
    [_subtitleLabel setBackgroundColor:[UIColor colorWithWhite:0 alpha:0.6f]];
    [_subtitleLabel setUserInteractionEnabled:YES];
    [_subtitleLabel setHidden:YES];
    [_stage addSubview:_subtitleLabel];
    UIPanGestureRecognizer *move =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moveSubtitles:)];
    [_subtitleLabel addGestureRecognizer:move];
    _controlsVisible = YES;
    [self scheduleHide];
    UIPanGestureRecognizer *edge =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(edgeBack:)];
    [edge setDelegate:self];
    [[self view] addGestureRecognizer:edge];
    _edgeBack = edge;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
       shouldReceiveTouch:(UITouch *)touch {
    if (gesture == _collapseDrag || gesture == _zoom) {
        UIView *hit = [touch view];
        while (hit != nil && hit != [self view]) {
            if (hit == _subtitleLabel) {
                return NO;
            }
            hit = [hit superview];
        }
    }
    UIView *hit = [touch view];
    while (hit != nil && hit != [self view]) {
        if ([hit isKindOfClass:[UIControl class]]) {
            return NO;
        }
        hit = [hit superview];
    }
    return YES;
}
- (BOOL)pointIsOnTrack:(CGPoint)point {
    return point.y > CGRectGetMinY([_track frame]) - 22;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (gesture == _edgeBack) {
        CGPoint start = [gesture locationInView:[self view]];
        if (start.x > 24) {
            return NO;
        }
        CGPoint move = [(UIPanGestureRecognizer *)gesture translationInView:[self view]];
        return fabs(move.x) > fabs(move.y);
    }
    if (gesture == _collapseDrag) {
        if (_fullscreenMode) {
            return NO;
        }
        if ([self pointIsOnTrack:[gesture locationInView:_overlay]]) {
            return NO;
        }
        if ([_page contentOffset].y > 0) {
            return NO;
        }
        CGPoint move = [(UIPanGestureRecognizer *)gesture translationInView:_stage];
        return move.y > 0 && move.y > fabs(move.x);
    }
    return YES;
}
- (void)holdPageScroll:(BOOL)hold {
    if (hold == _pageScrollHeld) {
        return;
    }
    _pageScrollHeld = hold;
    [_page setScrollEnabled:!hold];
}
- (void)collapseDragged:(UIPanGestureRecognizer *)gesture {
    if ([gesture state] == UIGestureRecognizerStateBegan) {
        [self holdPageScroll:YES];
        return;
    }
    if ([gesture state] == UIGestureRecognizerStateCancelled) {
        [self holdPageScroll:NO];
        return;
    }
    if ([gesture state] != UIGestureRecognizerStateEnded) {
        return;
    }
    [self holdPageScroll:NO];
    if (_fullscreenMode) {
        return;
    }
    CGPoint move = [gesture translationInView:_stage];
    if (move.y < 60 || fabs(move.x) > move.y) {
        return;
    }
    [self collapseTapped];
}
- (void)zoomed:(UIPinchGestureRecognizer *)gesture {
    if ([gesture state] == UIGestureRecognizerStateBegan) {
        _zoomUsed = NO;
        _zoomFrom = (_zoomScale > 0) ? _zoomScale : 1.0f;
        _zoomAnchor = [gesture locationInView:_videoHost];
        [self holdPageScroll:YES];
        return;
    }
    if ([gesture state] == UIGestureRecognizerStateEnded ||
        [gesture state] == UIGestureRecognizerStateCancelled) {
        [self holdPageScroll:NO];
        [self settleZoom];
        return;
    }
    if ([gesture state] != UIGestureRecognizerStateChanged || _zoomUsed) {
        return;
    }
    if (_fullscreenMode) {
        CGFloat wanted = _zoomFrom * [gesture scale];
        CGFloat scale = MAX((CGFloat)1.0, MIN((CGFloat)6.0, wanted));
        CGPoint middle = [gesture locationInView:_videoHost];
        _zoomShift = CGPointMake(_zoomShift.x + middle.x - _zoomAnchor.x,
                                 _zoomShift.y + middle.y - _zoomAnchor.y);
        _zoomAnchor = middle;
        _zoomScale = scale;
        _zoomShift = [self settledShift];
        [self applyZoom];
        if ([self shouldSnapToFill:scale]) {
            _zoomUsed = YES;
            [self resetZoom];
            [self setFillsScreen:YES];
            [self showNotice:YTLoc(@"Полосы убраны")];
        }
        if (scale <= 1.0f && wanted < 0.75f) {
            _zoomUsed = YES;
            [self resetZoom];
            [self fullscreenTapped];
        }
        return;
    }
    CGFloat scale = [gesture scale];
    if (scale > 1.5f) {
        _zoomUsed = YES;
        if (!_fullscreenMode) {
            [self fullscreenTapped];
        } else {
            [self setFillsScreen:YES];
        }
    } else if (scale < 0.75f) {
        _zoomUsed = YES;
        if (_fillsScreen) {
            [self setFillsScreen:NO];
        } else if (_fullscreenMode) {
            [self fullscreenTapped];
        }
    }
}
- (void)applyZoom {
    if (_playerLayer == nil) {
        return;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (_zoomScale <= 1.0f) {
        [_playerLayer setAffineTransform:CGAffineTransformIdentity];
    } else {
        CGAffineTransform move =
            CGAffineTransformMakeTranslation(_zoomShift.x, _zoomShift.y);
        [_playerLayer setAffineTransform:
            CGAffineTransformScale(move, _zoomScale, _zoomScale)];
    }
    [CATransaction commit];
}
- (void)resetZoom {
    _zoomScale = 1.0f;
    _zoomShift = CGPointZero;
    [self applyZoom];
}
- (CGPoint)settledShift {
    if (_zoomScale <= 1.0f) {
        return CGPointZero;
    }
    CGSize box = [_videoHost bounds].size;
    CGFloat limitX = box.width * (_zoomScale - 1.0f) / 2.0f;
    CGFloat limitY = box.height * (_zoomScale - 1.0f) / 2.0f;
    return CGPointMake(MAX(-limitX, MIN(limitX, _zoomShift.x)),
                       MAX(-limitY, MIN(limitY, _zoomShift.y)));
}
- (void)settleZoom {
    CGPoint settled = [self settledShift];
    if (settled.x == _zoomShift.x && settled.y == _zoomShift.y) {
        return;
    }
    _zoomShift = settled;
    [UIView animateWithDuration:0.2 animations:^{ [self applyZoom]; }];
}
- (CGFloat)fillRatio {
    CGSize frame = CGSizeZero;
    for (AVPlayerItemTrack *piece in [[_player currentItem] tracks]) {
        AVAssetTrack *track = [piece assetTrack];
        if ([[track mediaType] isEqualToString:AVMediaTypeVideo]) {
            frame = [track naturalSize];
            break;
        }
    }
    CGSize box = [_videoHost bounds].size;
    if (frame.width <= 0 || frame.height <= 0 || box.width <= 0 || box.height <= 0) {
        return 1.0f;
    }
    CGFloat video = frame.width / frame.height;
    CGFloat screen = box.width / box.height;
    return MAX(video / screen, screen / video);
}
- (BOOL)shouldSnapToFill:(CGFloat)scale {
    if (_fillsScreen) {
        return NO;
    }
    CGFloat ratio = [self fillRatio];
    return (ratio > 1.01f && ABS(scale - ratio) < 0.08f);
}
- (NSString *)videoGravity {
    return _fillsScreen
        ? AVLayerVideoGravityResizeAspectFill
        : AVLayerVideoGravityResizeAspect;
}
- (void)toggleFillsScreen {
    [self hideMenu];
    [self resetZoom];
    [self setFillsScreen:!_fillsScreen];
}
- (void)setFillsScreen:(BOOL)fills {
    if (_fillsScreen == fills) {
        return;
    }
    _fillsScreen = fills;
    [_playerLayer setVideoGravity:[self videoGravity]];
    NSLog(@"[YouTube/Плеер] Кадр %@", fills
        ? @"растянут по экрану — поля убраны, края обрезаны"
        : @"вписан целиком — поля вернулись");
}
- (void)edgeBack:(UIPanGestureRecognizer *)gesture {
    if ([gesture state] != UIGestureRecognizerStateEnded) {
        return;
    }
    CGPoint move = [gesture translationInView:[self view]];
    if (move.x < 60) {
        return;
    }
    [self teardownPlayer];
    [[YTHlsProxy shared] close];
    [YTNav pop];
}
- (UIImageView *)actionIcon:(NSString *)name into:(UIView *)parent {
    UIImageView *icon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [icon setImage:YTIcon(name)];
    [icon setContentMode:UIViewContentModeScaleAspectFit];
    [icon setUserInteractionEnabled:NO];
    [parent addSubview:icon];
    return icon;
}
- (void)buildDetails {
    _title = YTLabel(YTFontBold(18), [YTTheme primaryText], 0);
    [_title setText:_titleText];
    [_page addSubview:_title];
    _titleTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_titleTouch setHighlights:NO];
    {
        __weak YTPlayerViewController *weakSelf = self;
        [_titleTouch setOnTap:^{ [weakSelf openDescription]; }];
    }
    [_page addSubview:_titleTouch];
    _channelAvatar = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_channelAvatar setCircular:YES];
    [_channelAvatar setPlaceholderColor:[YTTheme avatarPlaceholder]];
    [_page addSubview:_channelAvatar];
    _channelName = YTLabel(YTFontMedium(15), [YTTheme primaryText], 1);
    [_page addSubview:_channelName];
    _channelSubs = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 1);
    [_page addSubview:_channelSubs];
    _subscribeFill = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_subscribeFill setCornerRadius:18];
    [_subscribeFill setFillColor:[YTTheme primaryActionBackground]];
    [_page addSubview:_subscribeFill];
    _subscribeLabel = YTLabel(YTFontSemiBold(13), [YTTheme primaryActionForeground], 1);
    [_subscribeLabel setTextAlignment:NSTextAlignmentCenter];
    [_subscribeLabel setText:YTLoc(@"Подписаться")];
    [_page addSubview:_subscribeLabel];
    _bellIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_bellIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_bellIcon setUserInteractionEnabled:NO];
    [_bellIcon setHidden:YES];
    [_page addSubview:_bellIcon];
    _bellChevron = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_bellChevron setImage:YTIcon(@"down_arrow")];
    [_bellChevron setContentMode:UIViewContentModeScaleAspectFit];
    [_bellChevron setUserInteractionEnabled:NO];
    [_bellChevron setHidden:YES];
    [_page addSubview:_bellChevron];
    _channelTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_channelTouch setHighlights:NO];
    {
        __weak YTPlayerViewController *weakSelf = self;
        [_channelTouch setOnTap:^{ [weakSelf openChannel]; }];
    }
    [_page addSubview:_channelTouch];
    _subscribeTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_subscribeTouch setHighlights:NO];
    {
        __weak YTPlayerViewController *weakSelf = self;
        [_subscribeTouch setOnTap:^{ [weakSelf subscribeTapped]; }];
    }
    [_page addSubview:_subscribeTouch];
    _actionScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_actionScroll setShowsHorizontalScrollIndicator:NO];
    [_actionScroll setShowsVerticalScrollIndicator:NO];
    [_actionScroll setScrollsToTop:NO];
    [_actionScroll setAlwaysBounceVertical:NO];
    [_actionScroll setDirectionalLockEnabled:YES];
    [_actionScroll setBackgroundColor:[UIColor clearColor]];
    [_page addSubview:_actionScroll];
    _votePill = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_votePill setCornerRadius:18];
    [_votePill setFillColor:[YTTheme surface]];
    [_actionScroll addSubview:_votePill];
    _likeIcon = [self actionIcon:@"pl_like" into:_actionScroll];
    _likeCount = YTLabel(YTFontRegular(14), [YTTheme primaryText], 1);
    [_actionScroll addSubview:_likeCount];
    _voteSeparator = [[UIView alloc] initWithFrame:CGRectZero];
    [_voteSeparator setBackgroundColor:[YTColor(0xF1F1F1) colorWithAlphaComponent:0.47]];
    [_actionScroll addSubview:_voteSeparator];
    _dislikeIcon = [self actionIcon:@"pl_dislike" into:_actionScroll];
    _dislikeCount = YTLabel(YTFontRegular(14), [YTTheme primaryText], 1);
    [_actionScroll addSubview:_dislikeCount];
    {
        __weak YTPlayerViewController *weakSelf = self;
        _likeTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [_likeTouch setHighlights:NO];
        [_likeTouch setOnTap:^{ [weakSelf rateTapped:@"like"]; }];
        [_actionScroll addSubview:_likeTouch];
        _dislikeTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [_dislikeTouch setHighlights:NO];
        [_dislikeTouch setOnTap:^{ [weakSelf rateTapped:@"dislike"]; }];
        [_actionScroll addSubview:_dislikeTouch];
        _shareTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [_shareTouch setHighlights:NO];
        [_shareTouch setOnTap:^{ [weakSelf shareTapped]; }];
        [_actionScroll addSubview:_shareTouch];
        _saveTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [_saveTouch setHighlights:NO];
        [_saveTouch setOnTap:^{ [weakSelf saveTapped]; }];
        [_actionScroll addSubview:_saveTouch];
        _downloadTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [_downloadTouch setHighlights:NO];
        [_downloadTouch setOnTap:^{ [weakSelf downloadTapped]; }];
        [_actionScroll addSubview:_downloadTouch];
    }
    _sharePill = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_sharePill setCornerRadius:18];
    [_sharePill setFillColor:[YTTheme surface]];
    [_actionScroll addSubview:_sharePill];
    _shareIcon = [self actionIcon:@"pl_send" into:_actionScroll];
    _shareLabel = YTLabel(YTFontRegular(14), [YTTheme primaryText], 1);
    [_shareLabel setText:YTLoc(@"Поделиться")];
    [_actionScroll addSubview:_shareLabel];
    _savePill = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_savePill setCornerRadius:18];
    [_savePill setFillColor:[YTTheme surface]];
    [_actionScroll addSubview:_savePill];
    _saveIcon = [self actionIcon:@"pl_save" into:_actionScroll];
    _saveLabel = YTLabel(YTFontRegular(14), [YTTheme primaryText], 1);
    [_saveLabel setText:YTLoc(@"Сохранить")];
    [_actionScroll addSubview:_saveLabel];
    [self applySaveButton];
    _downloadPill = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_downloadPill setCornerRadius:18];
    [_downloadPill setFillColor:[YTTheme surface]];
    [_actionScroll addSubview:_downloadPill];
    _downloadIcon = [self actionIcon:@"pl_download" into:_actionScroll];
    _downloadLabel = YTLabel(YTFontRegular(14), [YTTheme primaryText], 1);
    [_actionScroll addSubview:_downloadLabel];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(downloadsChanged)
                                                 name:YTDownloadsChangedNotification
                                               object:nil];
    _commentsCard = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_commentsCard setCornerRadius:12];
    [_commentsCard setFillColor:[YTTheme surface]];
    [_page addSubview:_commentsCard];
    _commentsTitle = YTLabel(YTFontBold(14), [YTTheme primaryText], 1);
    [_commentsTitle setText:YTLoc(@"Комментарии")];
    [_page addSubview:_commentsTitle];
    _commentAvatar = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_commentAvatar setCircular:YES];
    [_commentAvatar setPlaceholderColor:[YTTheme avatarPlaceholder]];
    [_page addSubview:_commentAvatar];
    _commentAuthor = YTLabel(YTFontMedium(12), [YTTheme secondaryText], 1);
    [_page addSubview:_commentAuthor];
    _commentTime = YTLabel(YTFontRegular(12), [YTTheme mutedText], 1);
    [_commentTime setTextAlignment:NSTextAlignmentRight];
    [_page addSubview:_commentTime];
    _commentText = YTLabel(YTFontRegular(13), [YTTheme primaryText], 2);
    [_page addSubview:_commentText];
    [_commentsCard setHidden:YES];
    _chapterCard = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_chapterCard setCornerRadius:12];
    [_chapterCard setHidden:YES];
    [_page addSubview:_chapterCard];
    _chapterHeader = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_chapterHeader setHighlights:NO];
    [_chapterHeader setHidden:YES];
    [_page addSubview:_chapterHeader];
    _chapterTitle = YTLabel(YTFontBold(14), [YTTheme primaryText], 1);
    [_chapterTitle setText:YTLoc(@"Главы")];
    [_chapterHeader addSubview:_chapterTitle];
    _chapterNow = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 1);
    [_chapterHeader addSubview:_chapterNow];
    _chapterChevron = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_chapterChevron setContentMode:UIViewContentModeScaleAspectFit];
    [_chapterChevron setUserInteractionEnabled:NO];
    [_chapterHeader addSubview:_chapterChevron];
    __weak YTPlayerViewController *weakChapterSelf = self;
    [_chapterHeader setOnTap:^{
        [weakChapterSelf toggleChapters];
    }];
    _queueCard = [[YTPillView alloc] initWithFrame:CGRectZero];
    [_queueCard setCornerRadius:12];
    [_queueCard setHidden:YES];
    [_page addSubview:_queueCard];
    _queueHeader = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_queueHeader setHighlights:NO];
    [_queueHeader setHidden:YES];
    [_page addSubview:_queueHeader];
    _queueTitle = YTLabel(YTFontBold(14), [YTTheme primaryText], 1);
    [_queueHeader addSubview:_queueTitle];
    _queuePosition = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 1);
    [_queueHeader addSubview:_queuePosition];
    _queueChevron = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_queueChevron setContentMode:UIViewContentModeScaleAspectFit];
    [_queueChevron setUserInteractionEnabled:NO];
    [_queueHeader addSubview:_queueChevron];
    __weak YTPlayerViewController *weakQueueSelf = self;
    [_queueHeader setOnTap:^{
        [weakQueueSelf toggleQueue];
    }];
    _side = [[UIScrollView alloc] initWithFrame:CGRectZero];
    [_side setBackgroundColor:[YTTheme background]];
    [_side setShowsVerticalScrollIndicator:NO];
    [_side setDelegate:self];
    [_side setHidden:YES];
    [[self view] addSubview:_side];
    _columnDivider = [[UIView alloc] initWithFrame:CGRectZero];
    [_columnDivider setBackgroundColor:[YTTheme divider]];
    [_columnDivider setHidden:YES];
    [[self view] addSubview:_columnDivider];
    _relatedTitle = YTLabel(YTFontSemiBold(14), [YTTheme primaryText], 1);
    [_relatedTitle setText:YTLoc(@"Похожие видео")];
    [_page addSubview:_relatedTitle];
    _challenge = [UIButton buttonWithType:UIButtonTypeCustom];
    [[_challenge titleLabel] setFont:YTFontMedium(14)];
    [_challenge setTitle:YTLoc(@"Пройти проверку") forState:UIControlStateNormal];
    [_challenge setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
    [_challenge setBackgroundColor:[YTTheme accentBlue]];
    [[_challenge layer] setCornerRadius:22];
    [_challenge setHidden:YES];
    [_challenge addTarget:self
                   action:@selector(passChallenge)
         forControlEvents:UIControlEventTouchUpInside];
    [[self view] addSubview:_challenge];
    _gateLabel = YTLabel(YTFontRegular(14), [UIColor whiteColor], 0);
    [_gateLabel setTextAlignment:NSTextAlignmentCenter];
    [_gateLabel setHidden:YES];
    [[self view] addSubview:_gateLabel];
    _status = YTLabel(YTFontRegular(14), [YTTheme mutedText], 0);
    [_status setTextAlignment:NSTextAlignmentCenter];
    [_page addSubview:_status];
    __weak YTPlayerViewController *weakSelf = self;
    YTTappableView *commentsTouch = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [commentsTouch setHighlights:NO];
    [commentsTouch setOnTap:^{ [weakSelf openComments]; }];
    [_page addSubview:commentsTouch];
    _commentsTouch = commentsTouch;
}
#pragma mark Скачивание
- (void)downloadTapped {
    if ([_videoId length] == 0) {
        return;
    }
    if (_askingHeights) {
        return;
    }
    if (_knownHeights != nil) {
        [self showQualityMenu:_knownHeights];
        return;
    }
    _askingHeights = YES;
    __weak YTPlayerViewController *weakSelf = self;
    [YTDownloads askHeightsFor:_videoId done:^(NSArray *heights) {
        YTPlayerViewController *me = weakSelf;
        if (me == nil) {
            return;
        }
        me->_askingHeights = NO;
        me->_knownHeights = [heights copy];
        [me showQualityMenu:heights];
    }];
}
- (void)showQualityMenu:(NSArray *)heights {
    if ([heights count] == 0) {
        UIAlertView *alert = [[UIAlertView alloc]
            initWithTitle:YTLoc(@"Скачать не выйдет")
                  message:YTLoc(@"YouTube не дал ни одной дорожки, которую "
                                @"можно было бы забрать целиком.")
                 delegate:nil
        cancelButtonTitle:YTLoc(@"Понятно")
        otherButtonTitles:nil];
        [alert show];
        return;
    }
    NSMutableArray *rows = [NSMutableArray array];
    __weak YTPlayerViewController *weakSelf = self;
    for (NSNumber *number in heights) {
        NSInteger height = [number integerValue];
        YTDownloadItem *have = [YTDownloads itemFor:_videoId height:height];
        NSString *title = [self downloadRowTitle:height];
        [rows addObject:[YTSheetRow choice:title
                                    picked:(have != nil && have.complete)
                                    action:^{
            [weakSelf startDownload:height];
        }]];
    }
    if (_downloadSheet == nil) {
        _downloadSheet = [[YTSettingsSheet alloc] initWithDark:NO];
    }
    _downloadRowHeights = [heights copy];
    _downloadRowsDone = [NSMutableSet set];
    for (NSNumber *number in heights) {
        YTDownloadItem *done = [YTDownloads itemFor:_videoId
                                             height:[number integerValue]];
        if (done != nil && done.complete) {
            [_downloadRowsDone addObject:number];
        }
    }
    [_downloadSheet setTitle:YTLoc(@"Качество для скачивания") rows:rows];
    [_downloadSheet openIn:[self view]];
}
- (NSString *)downloadRowTitle:(NSInteger)height {
    YTDownloadItem *have = [YTDownloads itemFor:_videoId height:height];
    NSString *title = [YTDownloads titleForHeight:height];
    if ([YTDownloads isBusy:_videoId height:height]) {
        return [title stringByAppendingFormat:@"  ·  %.0f%%  ·  %@",
                [have progress] * 100, YTLoc(@"остановить")];
    }
    if (have != nil && have.complete) {
        return [title stringByAppendingFormat:@"  ·  %@",
                [YTDownloads sizeText:have.gotBytes]];
    }
    if (have != nil) {
        return [title stringByAppendingFormat:@"  %.0f%%", [have progress] * 100];
    }
    return title;
}
- (void)refreshDownloadSheet {
    if (![_downloadSheet isOpen] || [_downloadRowHeights count] == 0) {
        return;
    }
    BOOL settled = NO;
    for (NSUInteger i = 0; i < [_downloadRowHeights count]; i++) {
        NSInteger height = [[_downloadRowHeights objectAtIndex:i] integerValue];
        YTDownloadItem *have = [YTDownloads itemFor:_videoId height:height];
        BOOL complete = (have != nil && have.complete);
        if (complete && ![_downloadRowsDone containsObject:
                             [NSNumber numberWithInteger:height]]) {
            settled = YES;
        }
        [_downloadSheet retitleRowAt:i to:[self downloadRowTitle:height]];
    }
    if (settled) {
        [self showQualityMenu:_downloadRowHeights];
    }
}
- (void)startDownload:(NSInteger)height {
    [_downloadSheet close];
    if ([YTDownloads isBusy:_videoId height:height]) {
        [YTDownloads stop:_videoId height:height];
        [self updateDownloadButton];
        return;
    }
    YTDownloadItem *have = [YTDownloads itemFor:_videoId height:height];
    if (have != nil && have.complete) {
        _removeHeight = height;
        _removeAlert = [[UIAlertView alloc]
            initWithTitle:YTLoc(@"Убрать скачанное?")
                  message:YTLoc(@"Файл ролика будет удалён с устройства.")
                 delegate:self
        cancelButtonTitle:YTLoc(@"Отмена")
        otherButtonTitles:YTLoc(@"Убрать"), nil];
        [_removeAlert show];
        return;
    }
    if ([YTSettings downloadAudioLanguage] == YTAudioLanguageAsk) {
        [self askTrackThenDownload:height];
        return;
    }
    [self beginDownload:height track:nil];
}
- (void)askTrackThenDownload:(NSInteger)height {
    __weak YTPlayerViewController *weakSelf = self;
    [YTDownloads askTracksFor:_videoId done:^(NSArray *tracks) {
        YTPlayerViewController *me = weakSelf;
        if (me == nil) {
            return;
        }
        if ([tracks count] < 2) {
            [me beginDownload:height track:nil];
            return;
        }
        [me showTrackMenu:tracks height:height];
    }];
}
- (void)showTrackMenu:(NSArray *)tracks height:(NSInteger)height {
    NSMutableArray *rows = [NSMutableArray array];
    __weak YTPlayerViewController *weakSelf = self;
    for (NSDictionary *track in tracks) {
        NSString *identifier = [track objectForKey:@"id"];
        [rows addObject:[YTSheetRow choice:[track objectForKey:@"title"]
                                    picked:[[track objectForKey:@"default"] boolValue]
                                    action:^{
            YTPlayerViewController *me = weakSelf;
            [me->_downloadSheet close];
            [me beginDownload:height track:identifier];
        }]];
    }
    if (_downloadSheet == nil) {
        _downloadSheet = [[YTSettingsSheet alloc] initWithDark:NO];
    }
    _downloadRowHeights = nil;
    [_downloadSheet setTitle:YTLoc(@"Язык звука") rows:rows];
    [_downloadSheet openIn:[self view]];
}
- (void)beginDownload:(NSInteger)height track:(NSString *)trackId {
    [YTDownloads start:_videoId title:[_title text]
               details:_details item:nil height:height audioTrack:trackId];
    [self updateDownloadButton];
}
- (void)alertView:(UIAlertView *)alert clickedButtonAtIndex:(NSInteger)index {
    if (alert != _removeAlert) {
        return;
    }
    _removeAlert = nil;
    if (index == [alert cancelButtonIndex]) {
        return;
    }
    [YTDownloads remove:_videoId height:_removeHeight];
    [self updateDownloadButton];
}
- (void)downloadsChanged {
    [self updateDownloadButton];
    [self refreshDownloadSheet];
}
- (void)updateDownloadButton {
    if (_downloadLabel == nil) {
        return;
    }
    NSArray *have = [YTDownloads itemsFor:_videoId];
    NSString *text = @"";
    BOOL downloaded = NO;
    for (YTDownloadItem *one in have) {
        if ([YTDownloads isBusy:_videoId height:one.height]) {
            text = [NSString stringWithFormat:@"%.0f%%", [one progress] * 100];
            downloaded = NO;
            break;
        }
        if (one.complete) {
            downloaded = YES;
            text = @"";
        } else if ([text length] == 0 && !downloaded) {
            text = [NSString stringWithFormat:@"%.0f%%", [one progress] * 100];
        }
    }
    [_downloadIcon setImage:downloaded
        ? YTTintedImage(YTIcon(@"pl_download"), [YTTheme accentBlue])
        : YTIcon(@"pl_download")];
    if ([[_downloadLabel text] isEqualToString:text]) {
        return;
    }
    [_downloadLabel setText:text];
    [[self view] setNeedsLayout];
}
- (void)openComments {
    if ([_chatToken length] > 0) {
        [self openLiveChatSheet];
        return;
    }
    if ([_commentsToken length] == 0) {
        return;
    }
    if (_commentsSheet == nil) {
        _commentsSheet = [[YTCommentsSheet alloc] initWithFrame:CGRectZero];
        [[self view] addSubview:_commentsSheet];
    }
    [[self view] bringSubviewToFront:_commentsSheet];
    [_commentsSheet setFrame:[[self view] bounds]];
    [_commentsSheet openWithToken:_commentsToken
                             page:_commentsPage
                            video:_videoId];
}
- (void)openLiveChatSheet {
    if (_commentsSheet == nil) {
        _commentsSheet = [[YTCommentsSheet alloc] initWithFrame:CGRectZero];
        [[self view] addSubview:_commentsSheet];
    }
    [[self view] bringSubviewToFront:_commentsSheet];
    [_commentsSheet setFrame:[[self view] bounds]];
    [_commentsSheet openWithLiveChat:_chatToken
                               items:_chatItems
                               video:_videoId
                             viewers:_viewsText
                             filters:_chatFilters];
}
- (void)passChallenge {
    NSString *videoId = _videoId;
    BOOL web = [YTWebAuth isSignedIn];
    __weak YTPlayerViewController *weakSelf = self;
    dispatch_block_t done = ^{
        YTPlayerViewController *player = weakSelf;
        if (player == nil) {
            return;
        }
        [player retryAfterChallenge];
    };
    YTChallengeViewController *screen = web
        ? [[YTChallengeViewController alloc] initWithVideoId:videoId done:done]
        : [[YTChallengeViewController alloc] initForLoginWithDone:done];
    [YTNav push:screen];
}
#pragma mark Дизлайки и «Сохранить»
- (void)loadDislikes {
    [_dislikeCount setText:nil];
    [[self view] setNeedsLayout];
    if (![YTSettings showsDislikes]) {
        return;
    }
    NSString *videoId = [_videoId copy];
    __weak YTPlayerViewController *weakSelf = self;
    YTAsync(^{
        NSNumber *count = [YTDislikes countFor:videoId];
        YTMain(^{
            YTPlayerViewController *screen = weakSelf;
            if (screen == nil || count == nil || ![videoId isEqualToString:screen->_videoId]) {
                return;
            }
            [screen->_dislikeCount setText:YTCompactCount([count longLongValue])];
            [[screen view] setNeedsLayout];
        });
    });
}
- (void)applySaveButton {
    BOOL signedIn = [YTAuth isSignedIn];
    [_savePill setHidden:!signedIn];
    [_saveTouch setHidden:!signedIn];
    [_saveIcon setHidden:!signedIn];
    [_saveLabel setHidden:!signedIn];
    [_saveIcon setImage:YTIcon(_savedSomewhere ? @"pl_save_on" : @"pl_save")];
    if ([self isViewLoaded]) {
        [[self view] setNeedsLayout];
    }
}
- (void)saveTapped {
    if (![YTAuth isSignedIn]) {
        [self showNotice:YTLoc(@"Войдите в аккаунт")];
        return;
    }
    if (_saveSheet == nil) {
        _saveSheet = [[YTSettingsSheet alloc] initWithDark:NO];
    }
    NSString *videoId = [_videoId copy];
    [_saveSheet setTitle:YTLoc(@"Выберите плейлист")
                    rows:[NSArray arrayWithObject:[YTSheetRow note:YTLoc(@"Загрузка…")]]];
    [_saveSheet openIn:[self view]];
    __weak YTPlayerViewController *weakSelf = self;
    YTAsync(^{
        NSArray *states = [YTApi playlistSaveStates:videoId];
        YTMain(^{
            [weakSelf fillSaveSheet:states forVideo:videoId];
        });
    });
}
- (void)fillSaveSheet:(NSArray *)states forVideo:(NSString *)videoId {
    if (![videoId isEqualToString:_videoId] || ![_saveSheet isOpen]) {
        return;
    }
    if (states == nil) {
        [_saveSheet setTitle:YTLoc(@"Выберите плейлист")
                        rows:[NSArray arrayWithObject:[YTSheetRow note:YTLoc(@"Не получилось")]]];
        return;
    }
    _saveStates = states;
    [self noteSavedIn:states];
    if ([states count] == 0) {
        [_saveSheet setTitle:YTLoc(@"Выберите плейлист")
                        rows:[NSArray arrayWithObject:[YTSheetRow note:YTLoc(@"Нет данных")]]];
        return;
    }
    __weak YTPlayerViewController *weakSelf = self;
    NSMutableArray *rows = [NSMutableArray array];
    for (NSMutableDictionary *state in states) {
        [rows addObject:[YTSheetRow choice:[state objectForKey:@"title"]
                                    picked:[[state objectForKey:@"contains"] boolValue]
                                    action:^{ [weakSelf toggleSave:state]; }]];
    }
    [_saveSheet setTitle:YTLoc(@"Выберите плейлист") rows:rows];
}
- (void)toggleSave:(NSMutableDictionary *)state {
    [_saveSheet close];
    BOOL save = ![[state objectForKey:@"contains"] boolValue];
    NSString *videoId = [_videoId copy];
    NSString *playlistId = [state objectForKey:@"playlistId"];
    NSString *title = [state objectForKey:@"title"];
    __weak YTPlayerViewController *weakSelf = self;
    YTAsync(^{
        BOOL done = [YTApi setVideo:videoId saved:save inPlaylist:playlistId];
        YTMain(^{
            YTPlayerViewController *screen = weakSelf;
            if (screen == nil) {
                return;
            }
            if (!done) {
                [screen showNotice:YTLoc(@"Не получилось")];
                return;
            }
            [state setObject:[NSNumber numberWithBool:save] forKey:@"contains"];
            if ([videoId isEqualToString:screen->_videoId]) {
                [screen noteSavedIn:screen->_saveStates];
            }
            [screen showNotice:(save
                ? YTLocF(@"Видео добавлено в плейлист «%@»", title)
                : YTLocF(@"Видео удалено из плейлиста «%@»", title))];
        });
    });
}
- (void)noteSavedIn:(NSArray *)states {
    BOOL any = NO;
    for (NSDictionary *state in states) {
        if ([[state objectForKey:@"contains"] boolValue]) {
            any = YES;
            break;
        }
    }
    _savedSomewhere = any;
    [self applySaveButton];
}
- (void)showNotice:(NSString *)text {
    if (_notice == nil) {
        _notice = YTLabel(YTFontRegular(14), [UIColor whiteColor], 1);
        [_notice setTextAlignment:NSTextAlignmentCenter];
        [_notice setNumberOfLines:2];
        [_notice setBackgroundColor:[UIColor colorWithWhite:0 alpha:0.8]];
        [[_notice layer] setCornerRadius:14];
        [_notice setClipsToBounds:YES];
        [_notice setAlpha:0];
        [[self view] addSubview:_notice];
    }
    [_notice setText:text];
    CGRect box = [[self view] bounds];
    CGFloat width = MIN(box.size.width - 48, (CGFloat)300);
    CGFloat textHeight = YTTextHeight(text, [_notice font], width - 16, 2);
    CGFloat height = MAX((CGFloat)28, ceil(textHeight) + 10);
    [_notice setFrame:CGRectMake((box.size.width - width) / 2,
                                 box.size.height - 92 - height, width, height)];
    [[self view] bringSubviewToFront:_notice];
    [UIView animateWithDuration:0.2 animations:^{ [_notice setAlpha:1]; }];
    [self performSelector:@selector(hideNotice) withObject:nil afterDelay:2.0];
}
- (void)hideNotice {
    [UIView animateWithDuration:0.3 animations:^{ [_notice setAlpha:0]; }];
}
- (void)showAddressWarning {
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
- (void)retryAfterChallenge {
    [_challenge setHidden:YES];
    [_gateLabel setHidden:YES];
    [_status setText:nil];
    [_busy start];
    [[self view] setNeedsLayout];
    [self load];
}
#pragma mark Загрузка
- (void)awaitBroadcastAt:(NSTimeInterval)scheduled generation:(NSInteger)generation {
    [self awaitBroadcastAt:scheduled said:nil generation:generation];
}
- (void)awaitBroadcastAt:(NSTimeInterval)scheduled
                    said:(NSString *)said
              generation:(NSInteger)generation {
    if (![_loadGeneration isCurrent:generation]) {
        return;
    }
    [_busy stop];
    _broadcastSaid = [said copy];
    _broadcastAt = scheduled;
    _broadcastTriedAt = 0;
    _broadcastResuming = NO;
    _broadcastEvery = 30;
    [self showBroadcastWait];
    [_broadcastWatch invalidate];
    _broadcastWatch = [NSTimer scheduledTimerWithTimeInterval:5.0
                                                       target:self
                                                     selector:@selector(tickBroadcast)
                                                     userInfo:nil
                                                      repeats:YES];
    NSLog(@"[YouTube/Плеер] Трансляция %@ — ждём", scheduled > 0
        ? [NSString stringWithFormat:@"назначена на %@",
              [NSDate dateWithTimeIntervalSince1970:scheduled]]
        : @"ещё не началась, час начала в ответе не назван");
}
- (void)awaitLiveResumeWithGeneration:(NSInteger)generation {
    if (![_loadGeneration isCurrent:generation]) {
        return;
    }
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    _broadcastAt = now;
    _broadcastTriedAt = now;
    _broadcastResuming = YES;
    _broadcastEvery = 5;
    [_status setText:YTLoc(@"Трансляция прервалась — ждём…")];
    [_broadcastWatch invalidate];
    _broadcastWatch = [NSTimer scheduledTimerWithTimeInterval:5.0
                                                       target:self
                                                     selector:@selector(tickBroadcast)
                                                     userInfo:nil
                                                      repeats:YES];
    NSLog(@"[YouTube/Плеер] Эфир без кусков — ждём возобновления, "
          @"пробуем каждые %.0f с", _broadcastEvery);
}
- (void)showBroadcastWait {
    if (_broadcastResuming) {
        [_status setText:YTLoc(@"Трансляция прервалась — ждём…")];
        return;
    }
    if (_broadcastAt <= 0) {
        [_status setText:[_broadcastSaid length] > 0
            ? _broadcastSaid
            : YTLoc(@"Трансляция ещё не началась — ждём…")];
        return;
    }
    NSTimeInterval left = _broadcastAt - [[NSDate date] timeIntervalSince1970];
    if (left <= 0) {
        [_status setText:YTLoc(@"Ждём начала трансляции…")];
        return;
    }
    if (left < 60) {
        [_status setText:YTLoc(@"Трансляция вот-вот начнётся")];
        return;
    }
    if (left < 3600) {
        [_status setText:YTLocF(@"Трансляция начнётся через %ld мин",
                                (long)(left / 60))];
        return;
    }
    NSDate *when = [NSDate dateWithTimeIntervalSince1970:_broadcastAt];
    NSDateFormatter *clock = [[NSDateFormatter alloc] init];
    [clock setTimeStyle:NSDateFormatterShortStyle];
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSUInteger units = NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit;
    NSDateComponents *today = [calendar components:units fromDate:[NSDate date]];
    NSDateComponents *day = [calendar components:units fromDate:when];
    BOOL sameDay = ([today year] == [day year]
                    && [today month] == [day month]
                    && [today day] == [day day]);
    [clock setDateStyle:sameDay ? NSDateFormatterNoStyle : NSDateFormatterMediumStyle];
    [_status setText:YTLocF(@"Трансляция начнётся %@", [clock stringFromDate:when])];
}
- (void)tickBroadcast {
    [self showBroadcastWait];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (!_broadcastResuming && _broadcastAt > 0 && now < _broadcastAt + 30) {
        return;
    }
    if (_broadcastTriedAt > 0 && now - _broadcastTriedAt < _broadcastEvery) {
        return;
    }
    _broadcastTriedAt = now;
    NSLog(@"[YouTube/Плеер] Пробуем взять трансляцию заново");
    _reloadStreamOnly = _broadcastResuming;
    [self load];
}
- (void)rescueLiveStall {
    YTHlsProxy *proxy = [YTHlsProxy shared];
    if (![proxy isLive]) {
        return;
    }
    if (_stalledFor >= 3.0 && !_liveStallNoted) {
        _liveStallNoted = YES;
        [_status setText:YTLoc(@"Трансляция прервалась — ждём…")];
    }
    [self restartLiveIfStarved];
}
- (void)restartLiveIfStarved {
    YTHlsProxy *proxy = [YTHlsProxy shared];
    if (![proxy isLive] || _broadcastResuming) {
        return;
    }
    NSTimeInterval starved = [proxy liveStarvedSeconds];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (starved >= 120.0 && now - _liveHardRestartAt > 60.0) {
        _liveHardRestartAt = now;
        NSLog(@"[YouTube/Плеер] Подача эфира молчит %.0f с — перезапускаем поток",
              starved);
        _reloadStreamOnly = YES;
        [self load];
    }
}
- (void)checkBroadcastOver {
    YTHlsProxy *proxy = [YTHlsProxy shared];
    if (![proxy isLive] || [proxy liveStarvedSeconds] < 20.0 || _broadcastChecking) {
        return;
    }
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - _broadcastCheckedAt < 30.0) {
        return;
    }
    _broadcastCheckedAt = now;
    _broadcastChecking = YES;
    NSString *videoId = _videoId;
    NSInteger generation = [_loadGeneration current];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSDictionary *player = [YTApi playerResponse:videoId];
        NSDictionary *about = [YTJson objectIn:player key:@"videoDetails"];
        BOOL alive = (player == nil)
            || [YTJson boolIn:about key:@"isLive"]
            || [YTJson boolIn:about key:@"isLiveNow"];
        YTMain(^{
            _broadcastChecking = NO;
            if (alive || ![_loadGeneration isCurrent:generation]) {
                return;
            }
            NSLog(@"[YouTube/Плеер] Трансляция завершена — доигрываем набранное");
            [[YTHlsProxy shared] endLive];
            [_busy stop];
            [_status setText:YTLoc(@"Трансляция завершена")];
        });
    });
}
- (void)stopBroadcastWait {
    [_broadcastWatch invalidate];
    _broadcastWatch = nil;
    _broadcastAt = 0;
    _broadcastTriedAt = 0;
    _broadcastResuming = NO;
}
- (void)load {
    [[YTNSig shared] prepare];
    [_broadcastWatch invalidate];
    _broadcastWatch = nil;
    BOOL streamOnly = _reloadStreamOnly;
    _reloadStreamOnly = NO;
    BOOL playerReady = _playingAdopted;
    NSString *videoId = _videoId;
    NSString *playlist = _playlistId;
    NSInteger generation = [_loadGeneration next];
    if (!streamOnly) {
        _sponsorSegments = nil;
        _sponsorMarksLogged = NO;
        _subtitleTracks = nil;
        _subtitleTrack = nil;
        _subtitleCues = nil;
        _storyboard = nil;
        _chapters = nil;
        [self applyChapters];
        _lastSkippedTo = -1;
        [_sheets removeAllObjects];
        [_subtitleLabel setHidden:YES];
    }
    if (!streamOnly) YTAsync(^{
        NSArray *segments = [YTSponsorBlock segmentsFor:videoId];
        YTMain(^{
            if (![_loadGeneration isCurrent:generation]) {
                NSLog(@"[YouTube/SponsorBlock] Вставки опоздали — ролик уже другой");
                return;
            }
            _sponsorSegments = segments;
            NSLog(@"[YouTube/SponsorBlock] Плееру передано вставок: %lu, "
                  @"длительность ролика %.0f с",
                  (unsigned long)[segments count], _duration);
            [self layoutMarks];
        });
    });
    YTAsync(^{
        if (!streamOnly) {
            NSDictionary *details = [YTApi videoDetails:videoId playlist:playlist];
            YTMain(^{
                if (![_videoId isEqualToString:videoId]) {
                    return;
                }
                if (details != nil) {
                    [self applyDetails:details];
                } else {
                    [self retryDetails:videoId playlist:playlist attempt:1];
                }
            });
        }
        NSDictionary *player = [YTApi playerResponse:videoId];
        NSDictionary *tracking = player;
        YTMain(^{
            if ([_loadGeneration isCurrent:generation] &&
                [YTJson objectIn:tracking key:@"playbackTracking"] != nil) {
                _trackingJson = tracking;
            }
        });
        NSArray *tracks = [YTSubtitles tracksIn:player];
        YTStoryboard *board = [YTStoryboard parse:[YTStoryboard specIn:player]];
        YTMain(^{
            if (![_loadGeneration isCurrent:generation]) {
                return;
            }
            _subtitleTracks = tracks;
            _storyboard = board;
        });
        if (playerReady) {
            NSArray *ready = [YTStreams formatsFrom:player];
            _playerJson = player;
            _formats = ([ready count] > 0 ? ready : nil);
            _heights = ([ready count] > 0
                        ? [YTStreams heightsIn:ready]
                        : [YTStreams sabrHeights]);
            return;
        }
        NSArray *formats = [YTStreams formatsFrom:player];
        NSDictionary *about = [YTJson objectIn:player key:@"videoDetails"];
        BOOL live = [YTJson boolIn:about key:@"isLive"] ||
                    [YTJson boolIn:about key:@"isLiveNow"];
        BOOL wantsSabr = ([YTSettings delivery] == YTDeliverySabr);
        BOOL sabrOffered = [YTJson textIn:[YTJson objectIn:player key:@"streamingData"]
                                      key:@"serverAbrStreamingUrl"] != nil;
        if ([formats count] > 0 && wantsSabr && sabrOffered) {
            NSLog(@"[YouTube/Плеер] Готовых адресов %lu, но настройка просит подачу",
                  (unsigned long)[formats count]);
        }
        if ([formats count] == 0 || (wantsSabr && sabrOffered)) {
            if (![_loadGeneration isCurrent:generation]) {
                return;
            }
            YTSabr *sabr = [YTStreams sabrFor:player
                                     maxHeight:_maxHeight
                                    audioTrack:_audioTrack
                                         exact:(_pickedHeight > 0)];
            if (![_loadGeneration isCurrent:generation]) {
                return;
            }
            if (sabr != nil) {
                NSString *local = [[YTHlsProxy shared] openWithSabr:sabr];
                if ([local length] > 0) {
                    NSLog(@"[YouTube/Плеер] Играем через подачу SABR");
            YTMain(^{ _broadcastResuming = NO; });
                    _playerJson = player;
                    _formats = nil;
                    _heights = [YTStreams sabrHeights];
                    if (!playerReady) {
                        YTMain(^{ [self startPlayer:local generation:generation]; });
                    }
                    return;
                }
            }
            if (wantsSabr && [formats count] == 0) {
                NSLog(@"[YouTube/Плеер] Подача не задалась — берём готовые адреса");
                [YTPlayerJs forgetPlayerId];
                NSDictionary *plain = [YTApi androidVrPlayerResponse:videoId];
                NSArray *plainFormats = [YTStreams formatsFrom:plain];
                if ([plainFormats count] > 0) {
                    player = plain;
                    formats = plainFormats;
                }
            } else if (wantsSabr) {
                NSLog(@"[YouTube/Плеер] Подача не задалась — играем готовыми "
                      @"адресами, они уже есть");
            }
        }
        if (live) {
            NSString *manifest = [YTJson textIn:
                [YTJson objectIn:player key:@"streamingData"] key:@"hlsManifestUrl"];
            if ([manifest length] > 0) {
                NSLog(@"[YouTube/Плеер] Эфир: подача не задалась — играем "
                      @"готовым плейлистом");
                _playerJson = player;
                _formats = nil;
                _heights = nil;
                YTMain(^{ [self startPlayer:manifest generation:generation]; });
                return;
            }
            NSLog(@"[YouTube/Плеер] Эфир, а готового плейлиста в ответе нет");
            YTMain(^{ [self awaitLiveResumeWithGeneration:generation]; });
            return;
        }
        if ([formats count] == 0) {
            NSString *progressive = [YTStreams progressiveUrlIn:player];
            if ([progressive length] > 0) {
                if (![_loadGeneration isCurrent:generation]) {
                    return;
                }
                NSString *local = [[YTHlsProxy shared] relayUrl:progressive
                                                       duration:[YTStreams lengthIn:player]];
                if ([local length] > 0) {
                    NSLog(@"[YouTube/Плеер] Играем склеенный поток");
                    _formats = nil;
                    _heights = nil;
                    if (!playerReady) {
                        YTMain(^{ [self startPlayer:local generation:generation]; });
                    }
                    return;
                }
            }
            NSString *manifest = [YTJson textIn:
                [YTJson objectIn:player key:@"streamingData"] key:@"hlsManifestUrl"];
            if ([manifest length] > 0) {
                NSLog(@"[YouTube/Плеер] Играем готовый HLS");
                _formats = nil;
                _heights = nil;
                YTMain(^{ [self startPlayer:manifest generation:generation]; });
                return;
            }
            NSTimeInterval scheduled = [YTApi scheduledStartIn:player];
            if (scheduled > 0 || [YTApi isUpcomingBroadcast:player]) {
                NSString *said = [YTApi offlineSlateTextIn:player];
                YTMain(^{
                    [self awaitBroadcastAt:scheduled
                                      said:said
                                generation:generation];
                });
                return;
            }
            if (_broadcastResuming) {
                NSLog(@"[YouTube/Плеер] Ждали возобновления эфира — он завершён");
                YTMain(^{
                    [self stopBroadcastWait];
                    [_busy stop];
                    [_status setText:YTLoc(@"Трансляция завершена")];
                });
                return;
            }
            BOOL gate = [YTApi isBotGate:player];
            YTMain(^{
                [_busy stop];
                [_status setText:gate ? nil : YTLoc(@"Не удалось получить поток")];
                BOOL web = [YTWebAuth isSignedIn];
                [_gateLabel setText:web
                    ? YTLoc(@"YouTube просит подтвердить, что вы не робот")
                    : YTLoc(@"YouTube упёрся в проверку. Входа по QR-коду ей мало — "
                            @"нужен ещё вход в браузере: кнопкой ниже либо в настройках "
                            @"приложения, строка «Вход в браузере»")];
                [_challenge setTitle:web ? YTLoc(@"Пройти проверку") : YTLoc(@"Войти в браузере")
                            forState:UIControlStateNormal];
                [_gateLabel setHidden:!gate];
                [_challenge setHidden:!gate];
                [[self view] setNeedsLayout];
            });
            return;
        }
        _formats = formats;
        _heights = [YTStreams heightsIn:formats];
        _playerJson = player;
        YTFormat *video = [YTStreams chooseVideo:formats maxHeight:_maxHeight];
        YTFormat *audio = [YTStreams chooseAudio:formats
                                  preferredTrack:([_audioTrack length] > 0
            ? _audioTrack
            : [YTStreams trackIdForMode:[YTSettings playbackAudioLanguage]
                              inFormats:formats])];
        _readyHeight = [video qualityTier];
        if (video == nil) {
            NSLog(@"[YouTube/Плеер] Подходящей дорожки нет: потолок %ldp, "
                  @"дорожек %lu", (long)_maxHeight, (unsigned long)[formats count]);
            NSString *progressive = [YTStreams progressiveUrlIn:player];
            if ([progressive length] > 0) {
                if (![_loadGeneration isCurrent:generation]) {
                    return;
                }
                NSString *local = [[YTHlsProxy shared] relayUrl:progressive
                                                       duration:[YTStreams lengthIn:player]];
                if ([local length] > 0) {
                    NSLog(@"[YouTube/Плеер] Играем склеенный поток");
                    _formats = nil;
                    _heights = nil;
                    if (!playerReady) {
                        YTMain(^{ [self startPlayer:local generation:generation]; });
                    }
                    return;
                }
            }
            YTMain(^{
                [_busy stop];
                [_status setText:YTLoc(@"Подходящей дорожки нет")];
            });
            return;
        }
        if (audio == nil) {
            NSLog(@"[YouTube/Плеер] Звуковой дорожки нет");
        }
        NSLog(@"[YouTube/Плеер] Выбрано: видео itag %ld (%ldp), звук itag %ld",
              (long)video.itag, (long)video.height, (long)audio.itag);
        if (![_loadGeneration isCurrent:generation]) {
            return;
        }
        NSString *wanted = _videoId;
        NSInteger videoItag = video.itag;
        NSInteger audioItag = audio.itag;
        NSDictionary *(^refresher)(void) = ^NSDictionary *(void) {
            NSDictionary *player = [YTApi playerResponse:wanted];
            NSArray *formats = [YTStreams formatsFrom:player];
            NSMutableDictionary *fresh = [NSMutableDictionary dictionary];
            for (YTFormat *format in formats) {
                if ([format.url length] == 0) {
                    continue;
                }
                if (format.itag == videoItag) {
                    [fresh setObject:format.url forKey:@"video"];
                } else if (format.itag == audioItag) {
                    [fresh setObject:format.url forKey:@"audio"];
                }
            }
            NSLog(@"[YouTube/Плеер] Спросили ссылки заново для %@: нашлось %lu",
                  wanted, (unsigned long)[fresh count]);
            return fresh;
        };
        NSString *url = [[YTHlsProxy shared] openWithVideo:video audio:audio];
        [[YTHlsProxy shared] setUrlRefresher:refresher];
        YTMain(^{
            if (url == nil) {
                [_busy stop];
                [_status setText:YTLoc(@"Поток не собрался")];
                return;
            }
            [self startPlayer:url generation:generation];
        });
    });
}
- (void)rateTapped:(NSString *)want {
    if ([_videoId length] == 0) {
        return;
    }
    if (![YTAuth isSignedIn]) {
        [self showNotice:YTLoc(@"Нужен вход в аккаунт")];
        return;
    }
    BOOL already = ([want isEqualToString:@"like"] && _liked) ||
                   ([want isEqualToString:@"dislike"] && _disliked);
    NSString *action = already ? @"none" : want;
    NSString *videoId = _videoId;
    NSString *params = [_rateParams objectForKey:
        [action stringByAppendingString:@"Params"]];
    YTAsync(^{
        [YTApi rate:videoId as:action params:params];
        NSDictionary *state = [YTApi watchState:videoId];
        YTMain(^{
            if (![videoId isEqualToString:_videoId]) {
                return;
            }
            NSString *likes = [state objectForKey:@"likes"];
            if ([likes length] > 0) {
                [_likeCount setText:likes];
            }
            _disliked = [action isEqualToString:@"dislike"];
            [self applyLiked:[state objectForKey:@"liked"] subscribed:nil];
            [[self view] setNeedsLayout];
        });
    });
}
- (void)shareTapped {
    if ([_videoId length] == 0) {
        return;
    }
    NSString *link = [@"https://youtu.be/" stringByAppendingString:_videoId];
    Class sheet = NSClassFromString(@"UIActivityViewController");
    if (sheet != nil) {
        NSArray *items = [NSArray arrayWithObjects:
            [[_title text] length] > 0 ? [_title text] : link, [NSURL URLWithString:link], nil];
        id controller = [[sheet alloc] initWithActivityItems:items
                                       applicationActivities:nil];
        [YTShare presentSheet:controller from:_shareTouch in:self];
        return;
    }
    [[UIPasteboard generalPasteboard] setString:link];
    [self showNotice:YTLoc(@"Ссылка скопирована")];
}
- (void)openChannel {
    if ([_channelId length] == 0) {
        return;
    }
    [self keepPlayingWhileLeaving];
    [YTNav openChannel:_channelId title:[_channelName text]];
}
- (void)keepPlayingWhileLeaving {
    if (_player == nil || _minimising) {
        return;
    }
    _minimising = YES;
    [self detachPlayerObservers];
    [YTMiniPlayer showWithPlayer:_player
                           layer:_playerLayer
                         videoId:_videoId
                           title:[_title text]
                           owner:self];
    _player = nil;
    _playerLayer = nil;
}
- (void)subscribeTapped {
    if ([_channelId length] == 0) {
        return;
    }
    if (_subscribed) {
        [self openBellMenu];
        return;
    }
    [self toggleSubscription];
}
- (void)openBellMenu {
    if (_bell == nil) {
        _bell = [[YTSettingsSheet alloc] initWithDark:NO];
    }
    __weak YTPlayerViewController *weakSelf = self;
    NSMutableArray *rows = [NSMutableArray array];
    [rows addObject:[YTSheetRow choice:YTLoc(@"Все")
                                picked:(_notifications == YTNotificationsAll)
                                action:^{ [weakSelf pickNotifications:YTNotificationsAll]; }]];
    [rows addObject:[YTSheetRow choice:YTLoc(@"По интересам")
                                picked:(_notifications == YTNotificationsPersonalized ||
                                        _notifications == YTNotificationsUnknown)
                                action:^{ [weakSelf pickNotifications:YTNotificationsPersonalized]; }]];
    [rows addObject:[YTSheetRow choice:YTLoc(@"Нет")
                                picked:(_notifications == YTNotificationsNone)
                                action:^{ [weakSelf pickNotifications:YTNotificationsNone]; }]];
    [rows addObject:[YTSheetRow command:@"unsubscribe"
                                  title:YTLoc(@"Отменить подписку")
                                 action:^{ [weakSelf unsubscribeFromMenu]; }]];
    [_bell setTitle:YTLoc(@"Оповещения") rows:rows];
    [_bell openIn:[self view]];
}
- (void)pickNotifications:(NSInteger)state {
    [_bell close];
    if (state == _notifications || [_channelId length] == 0) {
        return;
    }
    NSInteger previous = _notifications;
    NSString *channel = _channelId;
    _notifications = state;
    [self applyBellIcon];
    YTAsync(^{
        BOOL done = [YTApi setNotifications:state channel:channel];
        if (done) {
            return;
        }
        YTMain(^{
            _notifications = previous;
            [self applyBellIcon];
            [self showNotice:YTLoc(@"Не удалось изменить оповещения")];
        });
    });
}
- (void)unsubscribeFromMenu {
    [_bell close];
    [self toggleSubscription];
}
- (void)applyBellIcon {
    NSString *icon = @"notifications";
    if (_notifications == YTNotificationsAll)  { icon = @"notifications_all"; }
    if (_notifications == YTNotificationsNone) { icon = @"notifications_none"; }
    [_bellIcon setImage:YTIcon(icon)];
}
- (void)toggleSubscription {
    if ([_channelId length] == 0) {
        return;
    }
    BOOL wanted = !_subscribed;
    NSString *channel = _channelId;
    _subscribed = wanted;
    [self applyLiked:nil subscribed:[NSNumber numberWithBool:wanted]];
    YTAsync(^{
        BOOL done = [YTApi setSubscribed:wanted channel:channel];
        if (done) {
            return;
        }
        YTMain(^{
            _subscribed = !wanted;
            [self applyLiked:nil subscribed:[NSNumber numberWithBool:!wanted]];
        });
    });
}
- (void)applyLiked:(NSNumber *)liked subscribed:(NSNumber *)subscribed {
    if (liked != nil) {
        _liked = [liked boolValue];
        [_likeIcon setImage:YTIcon(_liked ? @"pl_like_on" : @"pl_like")];
        [_dislikeIcon setImage:YTIcon(_disliked ? @"pl_dislike_on" : @"pl_dislike")];
    }
    if (subscribed == nil) {
        return;
    }
    BOOL on = [subscribed boolValue];
    _subscribed = on;
    [_subscribeLabel setText:on ? YTLoc(@"Вы подписаны") : YTLoc(@"Подписаться")];
    [_subscribeLabel setTextColor:on ? [YTTheme secondaryText]
                                     : [YTTheme primaryActionForeground]];
    [_subscribeFill setFillColor:on ? [YTTheme surface]
                                    : [YTTheme primaryActionBackground]];
    [_bellIcon setHidden:!on];
    [_bellChevron setHidden:!on];
    if (on) {
        [self applyBellIcon];
    }
    [[self view] setNeedsLayout];
}
- (void)retryDetails:(NSString *)videoId
            playlist:(NSString *)playlist
             attempt:(NSInteger)attempt {
    if (attempt > 4) {
        NSLog(@"[YouTube/Плеер] Сведения о ролике так и не пришли — сдаёмся");
        return;
    }
    NSTimeInterval delay = 3.0 * attempt;
    NSLog(@"[YouTube/Плеер] Сведения о ролике не пришли — попытка %ld через %.0f с",
          (long)attempt + 1, delay);
    __weak YTPlayerViewController *weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        YTPlayerViewController *me = weak;
        if (me == nil || ![me->_videoId isEqualToString:videoId]) {
            return;
        }
        YTAsync(^{
            NSDictionary *details = [YTApi videoDetails:videoId playlist:playlist];
            YTMain(^{
                YTPlayerViewController *again = weak;
                if (again == nil || ![again->_videoId isEqualToString:videoId]) {
                    return;
                }
                if (details != nil) {
                    NSLog(@"[YouTube/Плеер] Сведения о ролике пришли с попытки %ld",
                          (long)attempt + 1);
                    [again applyDetails:details];
                } else {
                    [again retryDetails:videoId playlist:playlist attempt:attempt + 1];
                }
            });
        });
    });
}
- (void)applyDetails:(NSDictionary *)details {
    if (details == nil) {
        return;
    }
    NSString *title = [details objectForKey:@"title"];
    if ([title length] > 0) {
        [_title setText:title];
        [_fullscreenTitle setText:title];
    }
    NSString *channel = [details objectForKey:@"channelTitle"];
    [_channelName setText:channel];
    [_fullscreenAuthor setText:channel];
    [_channelSubs setText:[details objectForKey:@"subscribers"]];
    [_likeCount setText:[details objectForKey:@"likes"]];
    [self loadDislikes];
    _savedSomewhere = NO;
    [self applySaveButton];
    [_actionScroll setContentOffset:CGPointZero animated:NO];
    _rateParams = [details copy];
    _details = [details copy];
    _knownHeights = nil;
    [self updateDownloadButton];
    NSNumber *bell = [details objectForKey:@"notifications"];
    if (bell != nil) {
        _notifications = [bell integerValue];
    }
    [self applyLiked:[details objectForKey:@"liked"]
          subscribed:[details objectForKey:@"subscribed"]];
    _channelId = [[details objectForKey:@"channelId"] copy];
    NSString *avatar = [details objectForKey:@"channelThumbnail"];
    if ([avatar length] > 0) {
        [YTImageLoader loadInto:_channelAvatar url:avatar targetWidth:40];
    }
    _descriptionText = [[details objectForKey:@"description"] copy];
    _chapters = [self chaptersIn:_descriptionText];
    [self applyChapters];
    _viewsText = [[details objectForKey:@"views"] copy];
    _publishedText = [[details objectForKey:@"published"] copy];
    [self applyQueue:details];
    [self applyRelated:[details objectForKey:@"related"]];
    NSString *token = [details objectForKey:@"commentsToken"];
    _commentsToken = [token copy];
    [self stopLiveChat];
    _chatFilters = nil;
    [_commentsTitle setText:YTLoc(@"Комментарии")];
    _chatToken = [[details objectForKey:@"liveChatToken"] copy];
    if ([_chatToken length] > 0) {
        _chatItems = [NSMutableArray array];
        NSString *forVideo = [_videoId copy];
        __weak YTPlayerViewController *weakChat = self;
        YTAsync(^{
            NSArray *filters = [YTApi liveChatFiltersForVideo:forVideo];
            YTMain(^{
                YTPlayerViewController *screen = weakChat;
                if (screen != nil && [forVideo isEqualToString:screen->_videoId]) {
                    screen->_chatFilters = filters;
                }
            });
        });
        [_commentsTitle setText:YTLoc(@"Чат")];
        [self showCommentsNotice:YTLoc(@"Чат трансляции загружается…")];
        [self pollLiveChat];
    }
    if ([token length] == 0 && [_chatToken length] == 0) {
        [self showCommentsNotice:YTLoc(@"Комментарии к этому видео отключены")];
    }
    if ([token length] > 0) {
        YTAsync(^{
            NSDictionary *comments = [YTApi comments:token];
            YTMain(^{
                if ([token isEqualToString:_commentsToken]) {
                    _commentsPage = comments;
                }
                [self applyComments:comments];
            });
        });
    }
    [[self view] setNeedsLayout];
}
- (NSInteger)indexOfVideo:(NSString *)videoId in:(NSArray *)items {
    if ([videoId length] == 0) {
        return -1;
    }
    for (NSUInteger i = 0; i < [items count]; i++) {
        if ([[[items objectAtIndex:i] videoId] isEqualToString:videoId]) {
            return (NSInteger)i;
        }
    }
    return -1;
}
static NSString *YTJamPlaylistId = nil;
static NSMutableArray *YTJamItems = nil;
- (NSArray *)queueFrom:(NSArray *)fresh {
    BOOL mix = [_playlistId hasPrefix:@"RD"];
    if (!mix) {
        YTJamPlaylistId = nil;
        YTJamItems = nil;
        return fresh;
    }
    if (YTJamItems == nil || ![YTJamPlaylistId isEqualToString:_playlistId]) {
        YTJamPlaylistId = [_playlistId copy];
        YTJamItems = [NSMutableArray arrayWithArray:fresh];
        return YTJamItems;
    }
    NSInteger place = [self indexOfVideo:_videoId in:YTJamItems];
    BOOL atEnd = place < 0 || place >= (NSInteger)[YTJamItems count] - 1;
    if (!atEnd) {
        NSLog(@"[YouTube/Очередь] Микс не трогаем: %ld из %lu",
              (long)(place + 1), (unsigned long)[YTJamItems count]);
        return YTJamItems;
    }
    NSUInteger added = 0;
    for (YTVideoItem *item in fresh) {
        if ([self indexOfVideo:item.videoId in:YTJamItems] < 0) {
            [YTJamItems addObject:item];
            added++;
        }
    }
    NSLog(@"[YouTube/Очередь] Дошли до конца микса, дописано %lu, всего %lu",
          (unsigned long)added, (unsigned long)[YTJamItems count]);
    return YTJamItems;
}
- (void)applyQueue:(NSDictionary *)details {
    _queue = [self queueFrom:[details objectForKey:@"queue"]];
    BOOL has = [_queue count] > 0;
    [_queueCard setHidden:!has];
    [_queueHeader setHidden:!has];
    for (UIView *row in _queueRows) {
        [row removeFromSuperview];
    }
    [_queueRows removeAllObjects];
    _queueThumbs = [NSMutableArray array];
    _queueThumbsShown = [NSMutableIndexSet indexSet];
    if (!has) {
        return;
    }
    NSString *title = [details objectForKey:@"queueTitle"];
    [_queueTitle setText:[title length] > 0 ? title : YTLoc(@"Плейлист")];
    NSInteger index = [self indexOfVideo:_videoId in:_queue];
    if (index < 0) {
        index = [[details objectForKey:@"queueIndex"] integerValue];
    }
    [_queuePosition setText:YTLocF(@"%ld из %lu",
                                   (long)(index + 1), (unsigned long)[_queue count])];
    __weak YTPlayerViewController *weakSelf = self;
    for (NSUInteger i = 0; i < [_queue count]; i++) {
        YTVideoItem *item = [_queue objectAtIndex:i];
        YTTappableView *row = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [row setHighlights:NO];
        YTRoundedImageView *thumb = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
        [thumb setCornerRadius:8];
        [thumb setPlaceholderColor:[YTTheme videoPlaceholder]];
        [row addSubview:thumb];
        [_queueThumbs addObject:[NSArray arrayWithObjects:thumb, item.thumbnail ?: @"", nil]];
        UILabel *name = YTLabel(YTFontRegular(13), [YTTheme primaryText], 2);
        [name setText:item.title];
        [row addSubview:name];
        UILabel *author = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 1);
        [author setText:item.channelTitle];
        [row addSubview:author];
        YTPillView *marker = [[YTPillView alloc] initWithFrame:CGRectZero];
        [marker setCornerRadius:15];
        [marker setFillColor:[UIColor colorWithWhite:0 alpha:0.8]];
        [marker setHidden:(NSInteger)i != index];
        [row addSubview:marker];
        UIImageView *play = [[UIImageView alloc] initWithFrame:CGRectZero];
        [play setImage:YTDarkIcon(@"pl_play")];
        [play setContentMode:UIViewContentModeScaleAspectFit];
        [play setHidden:(NSInteger)i != index];
        [row addSubview:play];
        NSString *videoId = item.videoId;
        NSString *videoTitle = item.title;
        [row setOnTap:^{
            [weakSelf openQueueItem:videoId title:videoTitle];
        }];
        [[self listHost] addSubview:row];
        [_queueRows addObject:row];
    }
}
- (void)openQueueItem:(NSString *)videoId title:(NSString *)title {
    if ([videoId length] == 0 || [videoId isEqualToString:_videoId]) {
        return;
    }
    _videoId = [videoId copy];
    _titleText = [title copy];
    _pickedHeight = 0;
    _sabrFellBack = NO;
    _askedAudioTrack = NO;
    _rate = 1.0f;
    _duration = 0;
    _finished = NO;
    _watchReported = NO;
    _trackingJson = nil;
    _commentsToken = nil;
    _commentsPage = nil;
    [_title setText:title];
    [_fullscreenTitle setText:title];
    [self teardownPlayer];
    [[YTHlsProxy shared] close];
    if (_commentsSheet != nil && [_commentsSheet isOpen]) {
        [_commentsSheet close];
    }
    [_busy start];
    [_page setContentOffset:CGPointZero animated:NO];
    [self load];
}
- (void)toggleQueue {
    _queueCollapsed = !_queueCollapsed;
    [[self view] setNeedsLayout];
}
- (void)toggleChapters {
    _chaptersCollapsed = !_chaptersCollapsed;
    [[self view] setNeedsLayout];
}
- (void)applyChapters {
    BOOL has = [_chapters count] > 0;
    [_chapterCard setHidden:!has];
    [_chapterHeader setHidden:!has];
    for (UIView *row in _chapterRows) {
        [row removeFromSuperview];
    }
    [_chapterRows removeAllObjects];
    if (!has) {
        return;
    }
    __weak YTPlayerViewController *weakSelf = self;
    for (NSUInteger i = 0; i < [_chapters count]; i++) {
        NSDictionary *chapter = [_chapters objectAtIndex:i];
        YTTappableView *row = [[YTTappableView alloc] initWithFrame:CGRectZero];
        YTPillView *stamp = [[YTPillView alloc] initWithFrame:CGRectZero];
        [stamp setCornerRadius:4];
        [stamp setFillColor:[YTTheme surfaceHover]];
        [row addSubview:stamp];
        UILabel *time = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 1);
        [time setTextAlignment:NSTextAlignmentCenter];
        [time setText:[self clock:[[chapter objectForKey:@"start"] doubleValue]]];
        [row addSubview:time];
        UILabel *name = YTLabel(YTFontRegular(14), [YTTheme primaryText], 2);
        [name setText:[chapter objectForKey:@"title"]];
        [row addSubview:name];
        NSTimeInterval start = [[chapter objectForKey:@"start"] doubleValue];
        [row setOnTap:^{
            [weakSelf openChapterAt:start];
        }];
        [[self listHost] addSubview:row];
        [_chapterRows addObject:row];
    }
    [self refreshChapterHeader];
}
- (void)openChapterAt:(NSTimeInterval)start {
    NSLog(@"[YouTube/Плеер] Глава: перематываем на %.0f с", start);
    [self seekTo:start];
    _chaptersCollapsed = YES;
    [self refreshChapterHeader];
    [[self view] setNeedsLayout];
}
- (void)refreshChapterHeader {
    if ([_chapterCard isHidden]) {
        return;
    }
    NSString *now = [self chapterTitleAt:CMTimeGetSeconds([_player currentTime])];
    if ([now length] == 0) {
        now = YTLocF(@"Разделов: %lu", (unsigned long)[_chapters count]);
    }
    if ([[_chapterNow text] isEqualToString:now]) {
        return;
    }
    [_chapterNow setText:now];
}
- (void)applyRelated:(NSArray *)related {
    _related = related;
    while ([_relatedCards count] < [related count]) {
        YTVideoCard *card = [[YTVideoCard alloc] initWithFrame:CGRectZero];
        [card setThumbRadius:0];
        [[self listHost] addSubview:card];
        [_relatedCards addObject:card];
    }
    for (NSUInteger i = 0; i < [_relatedCards count]; i++) {
        YTVideoCard *card = [_relatedCards objectAtIndex:i];
        if (i >= [related count]) {
            [card setHidden:YES];
            [card releaseImages];
            continue;
        }
        if (!YTEagerPageImages() || _columnReleased) {
            [card releaseImages];
        }
        [card setHidden:NO];
        [card bind:[related objectAtIndex:i]];
    }
    [[self view] setNeedsLayout];
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(censusAfterRelated)
                                               object:nil];
    [self performSelector:@selector(censusAfterRelated) withObject:nil afterDelay:4.0];
}
#pragma mark Чат трансляции
- (void)stopLiveChat {
    [_chatTimer invalidate];
    _chatTimer = nil;
    _chatToken = nil;
    _chatItems = nil;
}
- (void)pollLiveChat {
    NSString *token = [_chatToken copy];
    if ([token length] == 0) {
        return;
    }
    NSInteger generation = [_loadGeneration current];
    __weak YTPlayerViewController *weakSelf = self;
    YTAsync(^{
        NSDictionary *page = [YTApi liveChat:token];
        YTMain(^{
            YTPlayerViewController *screen = weakSelf;
            if (screen == nil || ![screen->_loadGeneration isCurrent:generation]) {
                return;
            }
            [screen applyLiveChat:page after:token];
        });
    });
}
- (void)applyLiveChat:(NSDictionary *)page after:(NSString *)asked {
    if (![asked isEqualToString:_chatToken]) {
        return;
    }
    if (page == nil) {
        [self scheduleLiveChatAfter:10.0];
        return;
    }
    NSString *next = [page objectForKey:@"token"];
    if ([next length] > 0) {
        _chatToken = [next copy];
    }
    NSArray *fresh = [page objectForKey:@"items"];
    if ([fresh count] > 0) {
        if (_chatItems == nil) {
            _chatItems = [NSMutableArray array];
        }
        [_chatItems addObjectsFromArray:fresh];
        while ([_chatItems count] > 50) {
            [_chatItems removeObjectAtIndex:0];
        }
        [self showLiveChatItem:[_chatItems lastObject]];
    } else if ([_chatItems count] == 0) {
        [self showCommentsNotice:YTLoc(@"В чате пока тихо")];
    }
    NSNumber *wait = [page objectForKey:@"wait"];
    [self scheduleLiveChatAfter:(wait != nil ? [wait doubleValue] : 10.0)];
}
- (void)scheduleLiveChatAfter:(NSTimeInterval)wait {
    [_chatTimer invalidate];
    _chatTimer = [NSTimer scheduledTimerWithTimeInterval:MAX(2.0, wait)
                                                  target:self
                                                selector:@selector(pollLiveChat)
                                                userInfo:nil
                                                 repeats:NO];
}
- (void)showLiveChatItem:(NSDictionary *)item {
    if (item == nil) {
        return;
    }
    [_commentAuthor setText:[item objectForKey:@"author"]];
    [_commentTime setText:@""];
    [_commentText setText:YTClampText([item objectForKey:@"text"] ?: @"", 300)];
    [_commentAvatar setHidden:NO];
    [_commentAvatar setImage:nil];
    NSString *avatar = [item objectForKey:@"avatar"];
    if ([avatar length] > 0) {
        [YTImageLoader loadInto:_commentAvatar url:avatar targetWidth:24];
    }
    [_commentsCard setHidden:NO];
    [[self view] setNeedsLayout];
}
- (void)showCommentsNotice:(NSString *)notice {
    [_commentAuthor setText:@""];
    [_commentTime setText:@""];
    [_commentText setText:notice];
    [_commentAvatar setImage:nil];
    [_commentAvatar setHidden:YES];
    [_commentsCard setHidden:NO];
    [[self view] setNeedsLayout];
}
- (void)applyComments:(NSDictionary *)comments {
    NSArray *items = [comments objectForKey:@"items"];
    if ([items count] == 0) {
        NSString *said = [comments objectForKey:@"disabledMessage"];
        if ([said length] > 0) {
            [self showCommentsNotice:said];
        } else {
            [_commentsCard setHidden:YES];
            [[self view] setNeedsLayout];
        }
        return;
    }
    [_commentAvatar setHidden:NO];
    NSDictionary *first = [items objectAtIndex:0];
    [_commentAuthor setText:[first objectForKey:@"author"]];
    [_commentTime setText:[first objectForKey:@"published"]];
    [_commentText setText:YTClampText([first objectForKey:@"text"] ?: @"", 600)];
    NSString *avatar = [first objectForKey:@"avatar"];
    if ([avatar length] > 0) {
        [YTImageLoader loadInto:_commentAvatar url:avatar targetWidth:24];
    }
    [_commentsCard setHidden:NO];
    [[self view] setNeedsLayout];
}
#pragma mark Плеер
- (void)startPlayer:(NSString *)url {
    [self startPlayer:url generation:[_loadGeneration current]];
}
- (void)startPlayer:(NSString *)url generation:(NSInteger)generation {
    if (![_loadGeneration isCurrent:generation]) {
        NSLog(@"[YouTube/Плеер] Опоздавшая загрузка — плеер не поднимаем");
        return;
    }
    [self teardownPlayer];
    [[YTNSig shared] streamOpening];
    if (![url isEqualToString:_streamUrl]) {
        _stepDowns = 0;
    }
    _streamUrl = url;
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:[NSURL URLWithString:url]];
    _observedItem = item;
    _observingStatus = YES;
    [item addObserver:self forKeyPath:@"status" options:0 context:NULL];
    _player = [AVPlayer playerWithPlayerItem:item];
    _playerLayer = [AVPlayerLayer playerLayerWithPlayer:_player];
    _fillsScreen = NO;
    [self resetZoom];
    [_playerLayer setVideoGravity:[self videoGravity]];
    [_playerLayer setFrame:[_videoHost bounds]];
    [[_videoHost layer] addSublayer:_playerLayer];
    __weak YTPlayerViewController *weakSelf = self;
    _timeObserver = [_player addPeriodicTimeObserverForInterval:CMTimeMake(1, 2)
                                                          queue:dispatch_get_main_queue()
                                                     usingBlock:^(CMTime time) {
        [weakSelf tick];
    }];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(playbackFinished)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:item];
    [_playPause setImage:YTDarkIcon(@"pl_pause") forState:UIControlStateNormal];
    if (![[YTHlsProxy shared] isLive]) {
        NSTimeInterval resume = _resumeAt;
        if (resume > 0) {
            NSLog(@"[YouTube/Плеер] Продолжаем с %.0f с — здесь бросили", resume);
            [_player seekToTime:CMTimeMakeWithSeconds(resume, 600)
                toleranceBefore:CMTimeMakeWithSeconds(1.0, 600)
                 toleranceAfter:CMTimeMakeWithSeconds(1.0, 600)];
        }
    }
    [self playAtChosenRate];
    [self startStallWatch];
    [self showNowPlaying];
    [self askAudioTrackIfAsked];
}
- (void)askAudioTrackIfAsked {
    if (_askedAudioTrack
        || [YTSettings playbackAudioLanguage] != YTAudioLanguageAsk) {
        return;
    }
    if ([[self audioTracks] count] < 2) {
        return;
    }
    _askedAudioTrack = YES;
    [self openMenuPage:3];
    [_menu openIn:[self view]];
}
- (void)showNowPlaying {
    NSString *artwork = [_videoId length] > 0
        ? [NSString stringWithFormat:@"https://i.ytimg.com/vi/%@/hqdefault.jpg", _videoId]
        : nil;
    [YTNowPlaying showTitle:[_title text]
                    channel:[_channelName text]
                    artwork:artwork
                     player:_player
                   duration:_duration];
    [self takeRemoteCommands];
}
- (void)takeRemoteCommands {
    __weak YTPlayerViewController *weakSelf = self;
    [YTNowPlaying takeCommandsPlay:^{
        YTPlayerViewController *player = weakSelf;
        if (player != nil && [player->_player rate] <= 0) {
            [player playPauseTapped];
        }
    } pause:^{
        YTPlayerViewController *player = weakSelf;
        if (player != nil && [player->_player rate] > 0) {
            [player playPauseTapped];
        }
    } skip:^(NSTimeInterval seconds) {
        [weakSelf skipBy:seconds];
    } seekTo:^(NSTimeInterval seconds) {
        [weakSelf seekTo:seconds];
    }];
}
- (void)skipBy:(NSTimeInterval)seconds {
    if (_player == nil) {
        return;
    }
    NSTimeInterval now = CMTimeGetSeconds([_player currentTime]);
    if (isnan(now) || isinf(now)) {
        return;
    }
    NSTimeInterval target = now + seconds;
    if (target < 0) { target = 0; }
    if (_duration > 0 && target > _duration) { target = _duration - 1; }
    if (target < 0) { target = 0; }
    [self seekTo:target];
}
- (void)seekTo:(NSTimeInterval)target {
    if (_player == nil) {
        return;
    }
    _seekTarget = target;
    _finished = NO;
    [self showTime:target];
    if (!_awaitingSeek) {
        _seekWasPlaying = ([_player rate] > 0);
    }
    BOOL wasPlaying = _seekWasPlaying;
    _seekToken++;
    NSInteger token = _seekToken;
    _awaitingSeek = YES;
    [_player pause];
    [_busy start];
    CMTime time = CMTimeMakeWithSeconds(target, 600);
    CMTime slack = CMTimeMakeWithSeconds(0.5, 600);
    if ([_observedItem status] != AVPlayerItemStatusReadyToPlay) {
        [_player seekToTime:time toleranceBefore:slack toleranceAfter:slack];
        _awaitingSeek = NO;
        [_busy stop];
        return;
    }
    NSTimeInterval started = CFAbsoluteTimeGetCurrent();
    NSLog(@"[YouTube/Плеер] Перемотка на %.1f с (играл %@, запас %@)",
          target, wasPlaying ? @"да" : @"нет",
          [_observedItem isPlaybackBufferEmpty] ? @"пуст" : @"есть");
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(seekTimedOut)
                                               object:nil];
    [self performSelector:@selector(seekTimedOut) withObject:nil afterDelay:YTSeekPatience];
    __weak YTPlayerViewController *weakSelf = self;
    [_player seekToTime:time
        toleranceBefore:slack
         toleranceAfter:slack
      completionHandler:^(BOOL finished) {
        YTMain(^{
            YTPlayerViewController *player = weakSelf;
            if (player == nil) {
                return;
            }
            [player seekFinished:finished
                           after:CFAbsoluteTimeGetCurrent() - started
                           token:token];
        });
    }];
}
- (void)seekFinished:(BOOL)finished
               after:(NSTimeInterval)seconds
               token:(NSInteger)token {
    if (token != _seekToken) {
        return;
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(seekTimedOut)
                                               object:nil];
    if (!_awaitingSeek) {
        return;
    }
    _awaitingSeek = NO;
    NSLog(@"[YouTube/Плеер] Перемотка кончилась за %.0f мс (%@)",
          seconds * 1000.0, finished ? @"дошла" : @"перебита");
    if (_seekWasPlaying) {
        [self playAtChosenRate];
    } else {
        [_busy stop];
    }
    [self updateProgress];
    [YTNowPlaying refreshWithPlayer:_player duration:_duration];
}
- (void)seekTimedOut {
    if (!_awaitingSeek) {
        return;
    }
    NSLog(@"[YouTube/Плеер] Перемотка не ответила за %.0f с — отпускаем "
          @"(время плеера %.1f с, цель %.1f с, запас %@)",
          YTSeekPatience, CMTimeGetSeconds([_player currentTime]), _seekTarget,
          [_observedItem isPlaybackBufferEmpty] ? @"пуст" : @"есть");
    [self seekFinished:NO after:YTSeekPatience token:_seekToken];
}
- (BOOL)canBecomeFirstResponder {
    return YES;
}
- (void)remoteControlReceivedWithEvent:(UIEvent *)event {
    if ([event type] != UIEventTypeRemoteControl || _player == nil) {
        return;
    }
    switch ([event subtype]) {
        case UIEventSubtypeRemoteControlPlay:
            if ([_player rate] <= 0) {
                [self playPauseTapped];
            }
            break;
        case UIEventSubtypeRemoteControlPause:
            if ([_player rate] > 0) {
                [self playPauseTapped];
            }
            break;
        case UIEventSubtypeRemoteControlTogglePlayPause:
            [self playPauseTapped];
            break;
        case UIEventSubtypeRemoteControlNextTrack:
            [self skipBy:10];
            break;
        case UIEventSubtypeRemoteControlPreviousTrack:
            [self skipBy:-10];
            break;
        default:
            break;
    }
}
- (void)startStallWatch {
    [self stopStallWatch];
    _stallSeen = -1;
    _stalledFor = 0;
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
        [_busy stop];
    }
}
- (void)logPlaybackStats {
    if (_player == nil) {
        return;
    }
    AVPlayerItem *item = [_player currentItem];
    if (item == nil) {
        return;
    }
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - _statsSaidAt < 1.0) {
        return;
    }
    _statsSaidAt = now;
    double at = CMTimeGetSeconds([_player currentTime]);
    double health = 0;
    for (NSValue *value in [item loadedTimeRanges]) {
        CMTimeRange range = [value CMTimeRangeValue];
        double start = CMTimeGetSeconds(range.start);
        double end = start + CMTimeGetSeconds(range.duration);
        if (at >= start - 0.5 && at <= end && end - at > health) {
            health = end - at;
        }
    }
    double speed = [YTPlaybackStats speedKbps];
    AVPlayerItemAccessLogEvent *event = [[[item accessLog] events] lastObject];
    if (speed <= 0 && event != nil && [event observedBitrate] > 0) {
        speed = [event observedBitrate] / 1000.0;
    }
    long long total = (long long)[YTPlaybackStats totalBytes];
    long long delta = (_statsBytes <= 0) ? 0 : total - _statsBytes;
    _statsBytes = total;
    YTHlsProxy *proxy = [YTHlsProxy shared];
    YTSabr *sabr = [[YTHlsProxy shared] liveSabr];
    if (sabr == nil && !_sabrFellBack) {
        sabr = [YTStreams lastSabr];
    }
    NSMutableString *line = [NSMutableString stringWithFormat:
        @"запас %.2f с, скорость %.0f Кбит/с, за секунду %lld КБ, "
        @"время %.1f с, состояние %ld, темп %.2f, память %.0f МБ",
        health, speed, delta / 1024, at, (long)[item status], [_player rate],
        YTResidentMegabytes()];
    if (sabr != nil) {
        [line appendFormat:@", запрос №%ld, дорожки %ld/%ld",
            (long)[sabr requests], (long)[sabr playingItag], (long)[sabr audioItag]];
    } else {
        [line appendString:@", готовые адреса"];
    }
    if ([proxy isLive]) {
        [line appendFormat:@", набрано %.0f с, отставание %.0f с",
            [proxy liveFilledSeconds], [proxy liveLagSeconds]];
    }
    NSLog(@"[YouTube/Здоровье] %@", line);
}
- (void)noteLiveHealth {
    YTHlsProxy *proxy = [YTHlsProxy shared];
    if (![proxy isLive]) {
        return;
    }
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (now - _healthSaidAt < 2.0) {
        return;
    }
    _healthSaidAt = now;
    AVPlayerItem *item = [_player currentItem];
    if (item == nil) {
        return;
    }
    double at = CMTimeGetSeconds([_player currentTime]);
    double health = 0;
    for (NSValue *value in [item loadedTimeRanges]) {
        CMTimeRange range = [value CMTimeRangeValue];
        double start = CMTimeGetSeconds(range.start);
        double end = start + CMTimeGetSeconds(range.duration);
        if (at >= start - 0.5 && at <= end && end - at > health) {
            health = end - at;
        }
    }
    if (_healthBuffer > 0 && health < _healthBuffer - 0.5) {
        _healthFalls++;
    } else if (health > _healthBuffer + 0.5) {
        _healthFalls = 0;
    }
    _healthBuffer = health;
    NSLog(@"[YouTube/Запас] Буфер %.1f с, подача отстала от края на %.0f с, "
          @"набрано до %.0f с, ход %@",
          health,
          [proxy liveLagSeconds],
          [proxy liveFilledSeconds],
          [_player rate] > 0 ? @"идёт" : @"стоит");
}
- (void)renewLiveFeedIfStuck {
    YTHlsProxy *proxy = [YTHlsProxy shared];
    if (![proxy isLive] || _broadcastResuming || _playerJson == nil) {
        return;
    }
    NSTimeInterval starved = [proxy liveStarvedSeconds];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    BOOL thin = (_healthBuffer < 20.0)
        || (_healthBuffer < 45.0 && _healthFalls >= 3);
    NSTimeInterval needSilence = thin ? 20.0 : 30.0;
    NSTimeInterval needPause = thin ? 30.0 : 45.0;
    if (starved < needSilence || now - _feedRenewAt < needPause || _feedRenewing) {
        return;
    }
    _feedRenewAt = now;
    _feedRenewing = YES;
    NSString *videoId = [_videoId copy];
    NSInteger cap = _maxHeight;
    NSString *track = [_audioTrack copy];
    BOOL exact = (_pickedHeight > 0);
    NSLog(@"[YouTube/Плеер] Подача молчит %.0f с — берём свежую, показ не трогаем",
          starved);
    NSTimeInterval filled = [proxy liveFilledSeconds];
    NSTimeInterval lag = [proxy liveLagSeconds];
    NSTimeInterval resumeAt = filled;
    if (filled > 0 && lag > 10.0) {
        resumeAt = MAX(0.0, filled + lag - 40.0);
        NSLog(@"[YouTube/Плеер] Хвост отстал на %.0f с — свежую подачу сажаем "
              @"к краю, на %.0f с", lag, resumeAt);
    }
    YTAsync(^{
        NSDictionary *player = [YTApi playerResponse:videoId];
        [YTStreams setNextSabrLiveFrom:[[YTHlsProxy shared] liveSabr]];
        if (resumeAt > 0) {
            [YTStreams setNextSabrLiveStart:(lag > 10.0)
                ? resumeAt
                : MAX(0.0, resumeAt - 10.0)];
        }
        YTSabr *sabr = (player != nil)
            ? [YTStreams sabrFor:player maxHeight:cap audioTrack:track exact:exact]
            : nil;
        BOOL ok = (sabr != nil) && [[YTHlsProxy shared] renewLiveSabr:sabr];
        YTMain(^{
            _feedRenewing = NO;
            if (ok && player != nil) {
                _playerJson = player;
            } else {
                NSLog(@"[YouTube/Плеер] Свежая подача не собралась (%@) — "
                      @"оставляем старую",
                      (player == nil) ? @"ответа нет"
                        : (sabr == nil ? @"первый кусок не пришёл"
                                       : @"раздача не приняла"));
            }
        });
    });
}
- (void)watchStall {
    if (_player == nil) {
        return;
    }
    [self logPlaybackStats];
    [self noteLiveHealth];
    [self renewLiveFeedIfStuck];
    NSTimeInterval now = [self currentSeconds];
    BOOL playing = ([_player rate] > 0);
    BOOL moved = (now > _stallSeen + 0.01);
    _stallSeen = now;
    if (!playing || moved) {
        _stalledFor = 0;
        if (_liveStallNoted) {
            _liveStallNoted = NO;
            [_status setText:nil];
        }
        if (playing) {
            [self restartLiveIfStarved];
        }
        if (_stalled) {
            _stalled = NO;
            [_busy stop];
        }
        return;
    }
    _stalledFor += 0.25;
    [self checkBroadcastOver];
    [self rescueLiveStall];
    if (_stalledFor >= 0.5 && !_stalled) {
        _stalled = YES;
        [_busy start];
    }
    if (_stalledFor >= 6.0 && _stepDowns < 3) {
        _stalledFor = 0;
        if ([[YTHlsProxy shared] stepDownVideo]) {
            _stepDowns++;
        }
    }
}
- (void)logPlayerFailure:(AVPlayerItem *)item {
    NSError *error = [item error];
    NSError *inner = [[error userInfo] objectForKey:NSUnderlyingErrorKey];
    NSLog(@"[YouTube/Плеер] Отказ: %@ %ld%@; запросов до прокси дошло %lu",
          [error domain], (long)[error code],
          inner != nil ? [NSString stringWithFormat:@", внутри %@ %ld",
                             [inner domain], (long)[inner code]] : @"",
          (unsigned long)[[YTHlsProxy shared] playerRequests]);
    NSArray *events = [[item errorLog] events];
    NSUInteger from = [events count] > 4 ? [events count] - 4 : 0;
    for (NSUInteger i = from; i < [events count]; i++) {
        AVPlayerItemErrorLogEvent *event = [events objectAtIndex:i];
        NSLog(@"[YouTube/Плеер] Журнал плеера: %@ — %@ %ld, %@",
              [event URI], [event errorDomain], (long)[event errorStatusCode],
              [event errorComment] ?: @"без пояснений");
    }
    NSLog(@"[YouTube/Плеер] Прокси системы: %@", [[YTHlsProxy shared] systemProxyNote]);
}
- (void)observeValueForKeyPath:(NSString *)path
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context {
    if (object != _observedItem) {
        return;
    }
    AVPlayerItemStatus status = [_observedItem status];
    YTMain(^{
        if (status == AVPlayerItemStatusFailed) {
            NSLog(@"[YouTube/Плеер] Поток не открылся: %@",
                  [[_observedItem error] localizedDescription]);
            [self logPlayerFailure:_observedItem];
            if ([[YTHlsProxy shared] refusedByAddress]) {
                if (_refusalRetries < 3) {
                    _refusalRetries++;
                    NSLog(@"[YouTube/Плеер] Берём ссылку заново: адрес сменился "
                          @"(попытка %ld из 3)", (long)_refusalRetries);
                    [_status setText:@""];
                    [_busy start];
                    [self load];
                    return;
                }
                [_busy stop];
                [_status setText:YTLoc(@"Поток не загрузился")];
                [[self view] setNeedsLayout];
                [self showAddressWarning];
                return;
            }
            [_busy stop];
            [_status setText:YTLoc(@"Поток не загрузился")];
            [[self view] setNeedsLayout];
            return;
        }
        if (status == AVPlayerItemStatusReadyToPlay) {
            [[YTNSig shared] streamStarted];
            if (_rate > 1.0f) {
                [NSObject cancelPreviousPerformRequestsWithTarget:self
                                                         selector:@selector(applyFastRate)
                                                           object:nil];
                [self performSelector:@selector(applyFastRate) withObject:nil afterDelay:1.5];
            }
            _awaitingSeek = NO;
            if (!_watchReported && [self trackingJson] != nil) {
                _watchReported = YES;
                NSDictionary *json = [self trackingJson];
                YTAsync(^{ [YTApi reportWatched:json position:0]; });
                [self startWatchReports];
            }
            [self scheduleHide];
            _duration = [[YTHlsProxy shared] duration];
            if (_duration <= 0) {
                CMTime known = [_observedItem duration];
                if (CMTIME_IS_NUMERIC(known)) {
                    _duration = CMTimeGetSeconds(known);
                }
            }
            [_busy stop];
            [self updateProgress];
        }
    });
}
- (void)restartForTrackChangeAt:(NSTimeInterval)resume {
    if (_player == nil || [_streamUrl length] == 0) {
        return;
    }
    NSLog(@"[YouTube/Плеер] Дорожка сменилась — перезаводим декодер "
          @"с %.1f с", resume);
    _awaitingSeek = YES;
    _seekTarget = resume;
    NSString *url = _streamUrl;
    [[YTHlsProxy shared] forgetShownTrack];
    [self teardownPlayer];
    [self startPlayer:url];
    if (resume > 1) {
        CMTime slack = CMTimeMakeWithSeconds(0.1, 600);
        [_player seekToTime:CMTimeMakeWithSeconds(resume + 0.1, 600)
            toleranceBefore:slack
             toleranceAfter:slack];
    } else {
        _awaitingSeek = NO;
    }
}
- (void)tick {
    NSTimeInterval clock = [NSDate timeIntervalSinceReferenceDate];
    if (_watchReported && !_watchClosed && [_player rate] > 0 &&
        clock - _pendingNotedAt >= 5.0) {
        _pendingNotedAt = clock;
        NSTimeInterval shown = CMTimeGetSeconds([_player currentTime]);
        NSString *videoId = _videoId;
        if (shown > 0 && ![[YTHlsProxy shared] isLive]) {
            YTAsync(^{ [YTApi notePendingWatchPosition:shown video:videoId]; });
        }
    }
    NSTimeInterval change = (_seeking || _awaitingSeek)
        ? -1 : [[YTHlsProxy shared] trackChangeAt:[self currentSeconds]];
    if (change >= 0) {
        __weak YTPlayerViewController *weak = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weak restartForTrackChangeAt:change];
        });
        return;
    }
    if (_seeking) {
        return;
    }
    if (_awaitingSeek) {
        [self showTime:_seekTarget];
        return;
    }
    if ([_player rate] > 0) {
        [_busy stop];
    }
    [self updateProgress];
    NSTimeInterval now = [self currentSeconds];
    [self skipSponsorAt:now];
    [self showSubtitlesAt:now];
}
- (void)skipSponsorAt:(NSTimeInterval)now {
    if ([_sponsorSegments count] == 0 || _seeking || _awaitingSeek ||
        [_player rate] <= 0) {
        return;
    }
    for (YTSponsorSegment *segment in _sponsorSegments) {
        if (now < segment.start || now >= segment.end) {
            continue;
        }
        if (_lastSkippedTo == segment.end) {
            return;
        }
        _lastSkippedTo = segment.end;
        NSLog(@"[YouTube/SponsorBlock] Пропускаем %@: %.0f→%.0f с",
              segment.category, segment.start, segment.end);
        [self seekTo:segment.end];
        [self showNotice:YTLoc(@"Реклама пропущена")];
        return;
    }
}
- (void)showSubtitlesAt:(NSTimeInterval)now {
    if (_subtitleLabel == nil) {
        return;
    }
    if ([_subtitleCues count] == 0) {
        [_subtitleLabel setHidden:YES];
        return;
    }
    now += [YTSettings subtitleOffset];
    NSString *text = nil;
    for (YTSubtitleCue *cue in _subtitleCues) {
        if (now >= cue.start && now < cue.end) {
            text = cue.text;
            break;
        }
        if (cue.start > now) {
            break;
        }
    }
    [_subtitleLabel setText:text ?: @""];
    [_subtitleLabel setHidden:([text length] == 0)];
    [self layoutSubtitles];
}
- (void)layoutSubtitles {
    if (_subtitleLabel == nil || [_subtitleLabel isHidden]) {
        return;
    }
    CGRect box = [_stage bounds];
    if (box.size.width <= 0 || box.size.height <= 0) {
        return;
    }
    [_subtitleLabel setFont:YTFontSemiBold(_fullscreenMode ? 18 : 15)];
    CGFloat side = 12;
    CGFloat limit = box.size.width - side * 2;
    CGFloat height = YTTextHeight([_subtitleLabel text], [_subtitleLabel font],
                                  limit - 12, 3) + 8;
    CGSize text = [[_subtitleLabel text] sizeWithFont:[_subtitleLabel font]
                                    constrainedToSize:CGSizeMake(limit - 12, 1000)
                                        lineBreakMode:NSLineBreakByWordWrapping];
    CGFloat width = MIN(limit, ceil(text.width) + 16);
    CGFloat centerX = box.size.width * [YTSettings subtitlePlaceX];
    CGFloat centerY = box.size.height * [YTSettings subtitlePlace];
    CGFloat left = centerX - width / 2;
    CGFloat top = centerY - height / 2;
    if (left < side) { left = side; }
    if (top < side) { top = side; }
    if (left + width > box.size.width - side) {
        left = box.size.width - side - width;
    }
    if (top + height > box.size.height - side) {
        top = box.size.height - side - height;
    }
    [_subtitleLabel setFrame:CGRectMake(left, top, width, height)];
}
- (void)moveSubtitles:(UIPanGestureRecognizer *)gesture {
    CGRect box = [_stage bounds];
    if (box.size.width <= 0 || box.size.height <= 0) {
        return;
    }
    CGPoint shift = [gesture translationInView:_stage];
    CGPoint place = [_subtitleLabel center];
    place.x += shift.x;
    place.y += shift.y;
    [gesture setTranslation:CGPointZero inView:_stage];
    [YTSettings setSubtitlePlaceX:place.x / box.size.width];
    [YTSettings setSubtitlePlace:place.y / box.size.height];
    [self layoutSubtitles];
    [self scheduleHide];
}
- (NSString *)subtitleOffsetTitle {
    double offset = [YTSettings subtitleOffset];
    return YTLocF(@"%@%.2f с", offset >= 0 ? @"+" : @"", offset);
}
- (void)nudgeSubtitles:(double)delta {
    [self setSubtitleOffset:[YTSettings subtitleOffset] + delta];
}
- (void)setSubtitleOffset:(double)seconds {
    [YTSettings setSubtitleOffset:seconds];
    NSLog(@"[YouTube/Субтитры] Сдвиг: %@", [self subtitleOffsetTitle]);
    [self showSubtitlesAt:[self currentSeconds]];
    [self buildMenu];
}
- (void)pickSubtitles:(YTSubtitleTrack *)track {
    [self hideMenu];
    _subtitleTrack = track;
    _subtitleCues = nil;
    [_subtitleLabel setHidden:YES];
    if (track == nil) {
        NSLog(@"[YouTube/Субтитры] Выключены");
        return;
    }
    NSInteger generation = [_loadGeneration current];
    YTAsync(^{
        NSArray *cues = [YTSubtitles cuesFor:track];
        YTMain(^{
            if (![_loadGeneration isCurrent:generation] || _subtitleTrack != track) {
                return;
            }
            _subtitleCues = cues;
            [self showSubtitlesAt:[self currentSeconds]];
        });
    });
}
- (NSTimeInterval)currentSeconds {
    CMTime time = [_player currentTime];
    Float64 seconds = CMTimeGetSeconds(time);
    if (isnan(seconds) || isinf(seconds) || seconds < 0) {
        return 0;
    }
    return seconds;
}
- (NSString *)clock:(NSTimeInterval)seconds {
    NSInteger total = (NSInteger)seconds;
    NSInteger hours = total / 3600;
    NSInteger minutes = (total % 3600) / 60;
    NSInteger rest = total % 60;
    if (hours > 0) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld",
                (long)hours, (long)minutes, (long)rest];
    }
    return [NSString stringWithFormat:@"%ld:%02ld", (long)minutes, (long)rest];
}
- (void)updateProgress {
    [self showTime:[self currentSeconds]];
}
- (NSString *)chapterTitleAt:(NSTimeInterval)position {
    NSString *title = nil;
    double best = -1;
    for (NSDictionary *chapter in _chapters) {
        NSString *name = [chapter objectForKey:@"title"];
        if ([name length] == 0) {
            continue;
        }
        double start = [[chapter objectForKey:@"start"] doubleValue];
        if (start <= position && start >= best) {
            best = start;
            title = name;
        }
    }
    return title;
}
- (NSString *)timeTextAt:(NSTimeInterval)position {
    NSString *text = [NSString stringWithFormat:@"%@ / %@",
        [self clock:position], [self clock:_duration]];
    NSString *chapter = [self chapterTitleAt:position];
    if ([chapter length] == 0) {
        return text;
    }
    return [NSString stringWithFormat:@"%@ · %@", text, chapter];
}
- (void)showTime:(NSTimeInterval)now {
    [_time setText:[self timeTextAt:now]];
    [self refreshChapterHeader];
    [self layoutTimePill];
    [self placeProgress:(_duration > 0 ? now / _duration : 0)];
}
- (void)placeProgress:(double)share {
    if (share < 0) { share = 0; }
    if (share > 1) { share = 1; }
    CGRect box = [_track frame];
    [_trackFill setFrame:CGRectMake(box.origin.x, box.origin.y,
                                    box.size.width * share, box.size.height)];
    [_thumb setCenter:CGPointMake(box.origin.x + box.size.width * share,
                                  box.origin.y + box.size.height / 2)];
    [self layoutMarks];
}
- (void)layoutMarks {
    CGRect box = [_track frame];
    if (box.size.width <= 0 || _duration <= 0) {
        if ([_sponsorSegments count] > 0) {
            NSLog(@"[YouTube/SponsorBlock] Отметки некуда ставить: полоса %.0f, "
                  @"длительность %.0f", box.size.width, _duration);
        }
        return;
    }
    if (_marks == nil) {
        _marks = [NSMutableArray array];
    }
    NSUInteger used = 0;
    for (YTSponsorSegment *segment in _sponsorSegments) {
        CGFloat from = box.origin.x + box.size.width * (segment.start / _duration);
        CGFloat to = box.origin.x + box.size.width * (segment.end / _duration);
        UIView *mark = [self markAt:used++];
        [mark setBackgroundColor:YTColor(0x00D400)];
        [mark setFrame:CGRectMake(from, box.origin.y,
                                  MAX((CGFloat)1, to - from), box.size.height)];
        if (!_sponsorMarksLogged) {
            NSLog(@"[YouTube/SponsorBlock] Отметка %.0f–%.0f с → x %.0f ширина %.0f "
                  @"(полоса %.0f…%.0f)",
                  segment.start, segment.end, from, MAX((CGFloat)1, to - from),
                  box.origin.x, box.origin.x + box.size.width);
        }
    }
    if ([_sponsorSegments count] > 0) {
        _sponsorMarksLogged = YES;
    }
    for (NSDictionary *chapter in _chapters) {
        double seconds = [[chapter objectForKey:@"start"] doubleValue];
        if (seconds <= 0 || seconds >= _duration) {
            continue;
        }
        UIView *mark = [self markAt:used++];
        [mark setBackgroundColor:[UIColor blackColor]];
        [mark setFrame:CGRectMake(box.origin.x + box.size.width * (seconds / _duration) - 1,
                                  box.origin.y, 2, box.size.height)];
    }
    for (NSUInteger i = used; i < [_marks count]; i++) {
        [[_marks objectAtIndex:i] setHidden:YES];
    }
}
- (UIView *)markAt:(NSUInteger)index {
    while ([_marks count] <= index) {
        UIView *mark = [[UIView alloc] initWithFrame:CGRectZero];
        [mark setUserInteractionEnabled:NO];
        [_overlay insertSubview:mark aboveSubview:_trackFill];
        [_marks addObject:mark];
    }
    UIView *mark = [_marks objectAtIndex:index];
    [mark setHidden:NO];
    return mark;
}
- (void)playbackFinished {
    if (![NSThread isMainThread]) {
        YTMain(^{ [self playbackFinished]; });
        return;
    }
    _finished = YES;
    _meantToPlay = NO;
    [self stopWatchReports:YES];
    [_busy stop];
    [_playPause setImage:YTDarkIcon(@"pl_replay") forState:UIControlStateNormal];
    [self showControls];
    [self playNextInQueue];
}
- (void)playNextInQueue {
    if (![YTSettings autoplayNextInQueue] || [_queue count] == 0) {
        return;
    }
    NSInteger place = [self indexOfVideo:_videoId in:_queue];
    if (place < 0 || place + 1 >= (NSInteger)[_queue count]) {
        NSLog(@"[YouTube/Очередь] Ролик доиграл, следующего нет");
        return;
    }
    YTVideoItem *next = [_queue objectAtIndex:(NSUInteger)(place + 1)];
    NSLog(@"[YouTube/Очередь] Ролик доиграл, включаем следующий: %@", next.title);
    [self openQueueItem:next.videoId title:next.title];
}
- (void)detachPlayerObservers {
    [self stopStallWatch];
    if (_timeObserver != nil) {
        [_player removeTimeObserver:_timeObserver];
        _timeObserver = nil;
    }
    if (_observedItem != nil) {
        if (_observingStatus) {
            [_observedItem removeObserver:self forKeyPath:@"status"];
            _observingStatus = NO;
        }
        [[NSNotificationCenter defaultCenter]
            removeObserver:self
                      name:AVPlayerItemDidPlayToEndTimeNotification
                    object:_observedItem];
        _observedItem = nil;
    }
}
- (void)startWatchReports {
    [self stopWatchReports:NO];
    _watchSegmentFrom = 0;
    _watchSegmentAt = [NSDate timeIntervalSinceReferenceDate];
    _watchPings = 0;
    _watchClosed = NO;
    _watchTimer = [NSTimer scheduledTimerWithTimeInterval:10.0
                                                   target:self
                                                 selector:@selector(reportWatchSegment)
                                                 userInfo:nil
                                                  repeats:YES];
}
- (void)reportWatchSegment {
    if (_player == nil || [self trackingJson] == nil || [_player rate] <= 0) {
        return;
    }
    _watchPings++;
    if (_watchPings == 3) {
        [_watchTimer invalidate];
        _watchTimer = [NSTimer scheduledTimerWithTimeInterval:40.0
                                                       target:self
                                                     selector:@selector(reportWatchSegment)
                                                     userInfo:nil
                                                      repeats:YES];
    }
    [self sendWatchSegmentFinal:NO];
}
- (NSDictionary *)trackingJson {
    return _trackingJson != nil ? _trackingJson : _playerJson;
}
- (void)sendWatchSegmentFinal:(BOOL)final {
    if ([self trackingJson] == nil || !_watchReported || _watchClosed) {
        return;
    }
    if (final) {
        _watchClosed = YES;
    }
    NSTimeInterval at = CMTimeGetSeconds([_player currentTime]);
    if (!(at > 0)) {
        at = _watchSegmentFrom;
    }
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSTimeInterval spent = MAX(0.0, now - _watchSegmentAt);
    if (!final && at <= _watchSegmentFrom + 0.5) {
        return;
    }
    NSDictionary *json = [self trackingJson];
    NSTimeInterval from = _watchSegmentFrom;
    _watchSegmentFrom = at;
    _watchSegmentAt = now;
    YTAsync(^{
        [YTApi reportWatched:json position:at from:from elapsed:spent final:final];
    });
}
- (void)miniPlayerWillClose {
    [self stopWatchReports:_watchReported];
}
- (void)stopWatchReports:(BOOL)closing {
    [_watchTimer invalidate];
    _watchTimer = nil;
    if (closing) {
        [self sendWatchSegmentFinal:YES];
    }
}
- (void)teardownPlayer {
    [self stopWatchReports:_watchReported];
    [self stopBroadcastWait];
    [self detachPlayerObservers];
    [_player pause];
    [_playerLayer removeFromSuperlayer];
    _playerLayer = nil;
    _player = nil;
    _playingAdopted = NO;
    [YTNowPlaying clear];
    [YTNowPlaying releaseCommands];
}
#pragma mark Пульт
- (void)stageTapped {
    if (_controlsVisible) {
        [self hideControls];
    } else {
        [self showControls];
    }
}
- (void)showControls {
    _controlsVisible = YES;
    [UIView animateWithDuration:0.2 animations:^{ [_overlay setAlpha:1]; }];
    [self scheduleHide];
}
- (void)hideControls {
    if (_player == nil) {
        [self scheduleHide];
        return;
    }
    if ([_player rate] == 0) {
        return;
    }
    _controlsVisible = NO;
    [UIView animateWithDuration:0.2 animations:^{ [_overlay setAlpha:0]; }];
}
- (void)scheduleHide {
    [_hideTimer invalidate];
    _hideTimer = [NSTimer scheduledTimerWithTimeInterval:YTControlsTimeout
                                                  target:self
                                                selector:@selector(hideControls)
                                                userInfo:nil
                                                 repeats:NO];
}
- (void)playPauseTapped {
    if (_finished) {
        _finished = NO;
        [_player seekToTime:kCMTimeZero];
        [self resumeAtChosenRate];
        [_playPause setImage:YTDarkIcon(@"pl_pause") forState:UIControlStateNormal];
        [self scheduleHide];
        return;
    }
    if ([_player rate] > 0) {
        _meantToPlay = NO;
        [_player pause];
        [_playPause setImage:YTDarkIcon(@"pl_play") forState:UIControlStateNormal];
    } else {
        [self resumeAtChosenRate];
        [_playPause setImage:YTDarkIcon(@"pl_pause") forState:UIControlStateNormal];
        [self scheduleHide];
    }
    [YTNowPlaying refreshWithPlayer:_player duration:_duration];
}
- (void)collapseTapped {
    if (_fullscreenMode) {
        [self fullscreenTapped];
        return;
    }
    if (_player != nil) {
        _minimising = YES;
        [self detachPlayerObservers];
        [YTMiniPlayer showWithPlayer:_player
                               layer:_playerLayer
                             videoId:_videoId
                               title:[_title text]
                               owner:self];
        _player = nil;
        _playerLayer = nil;
    }
    [YTNav pop];
}
#pragma mark Меню качества
- (void)settingsTapped {
    [self showControls];
    if ([_menu isOpen]) {
        [self hideMenu];
        return;
    }
    _menuPage = 0;
    [self buildMenu];
    [_menu openIn:[self view]];
}
- (void)openDescription {
    if ([_descriptionText length] == 0) {
        [self showNotice:YTLoc(@"Описания у ролика нет")];
        return;
    }
    if (_descriptionSheet == nil) {
        _descriptionSheet = [[YTSettingsSheet alloc] initWithDark:NO];
    }
    [_descriptionSheet setTitle:YTLoc(@"Описание")
                           note:[self aboutLine]
                           text:_descriptionText];
    [_descriptionSheet openIn:[self view]];
}
- (NSString *)aboutLine {
    NSMutableArray *parts = [NSMutableArray array];
    if ([_viewsText length] > 0) {
        [parts addObject:_viewsText];
    }
    NSString *when = [self publishedToday] ?: _publishedText;
    if ([when length] > 0) {
        [parts addObject:when];
    }
    return [parts componentsJoinedByString:@" · "];
}
- (NSString *)publishedToday {
    NSDictionary *microformat = [YTJson findFirst:@"playerMicroformatRenderer"
                                               in:_playerJson
                                            limit:2000];
    NSString *stamp = [YTJson textIn:microformat key:@"publishDate"];
    if ([stamp length] == 0) {
        stamp = [YTJson textIn:microformat key:@"uploadDate"];
    }
    NSDate *date = [self dateFromStamp:stamp];
    if (date == nil || ![self isToday:date]) {
        return nil;
    }
    NSDateFormatter *clock = [[NSDateFormatter alloc] init];
    [clock setDateStyle:NSDateFormatterNoStyle];
    [clock setTimeStyle:NSDateFormatterShortStyle];
    return YTLocF(@"Сегодня, %@", [clock stringFromDate:date]);
}
- (NSDate *)dateFromStamp:(NSString *)stamp {
    if ([stamp length] < 19 || [stamp rangeOfString:@"T"].location == NSNotFound) {
        return nil;
    }
    NSMutableString *text = [NSMutableString stringWithString:stamp];
    if ([text hasSuffix:@"Z"]) {
        [text replaceCharactersInRange:NSMakeRange([text length] - 1, 1)
                            withString:@"+0000"];
    } else if ([text length] > 6) {
        NSRange tail = NSMakeRange([text length] - 3, 1);
        if ([[text substringWithRange:tail] isEqualToString:@":"]) {
            [text deleteCharactersInRange:tail];
        }
    }
    NSDateFormatter *reader = [[NSDateFormatter alloc] init];
    [reader setLocale:[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"]];
    [reader setDateFormat:@"yyyy-MM-dd'T'HH:mm:ssZ"];
    return [reader dateFromString:text];
}
- (BOOL)isToday:(NSDate *)date {
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSUInteger parts = NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit;
    NSDateComponents *then = [calendar components:parts fromDate:date];
    NSDateComponents *now = [calendar components:parts fromDate:[NSDate date]];
    return ([then year] == [now year] &&
            [then month] == [now month] &&
            [then day] == [now day]);
}
- (void)buildMenu {
    if (_menu == nil) {
        _menu = [[YTSettingsSheet alloc] initWithDark:NO];
    }
    __weak YTPlayerViewController *weakSelf = self;
    NSMutableArray *options = [NSMutableArray array];
    if (_menuPage == 0) {
        [options addObject:[YTSheetRow section:@"pl_quality"
                                        title:YTLoc(@"Качество")
                                        value:[self qualityTitle]
                                       action:^{ [weakSelf openMenuPage:1]; }]];
        [options addObject:[YTSheetRow section:@"pl_speed"
                                        title:YTLoc(@"Скорость воспроизведения")
                                        value:[self rateTitle]
                                       action:^{ [weakSelf openMenuPage:2]; }]];
        if ([[self audioTracks] count] > 1) {
            [options addObject:[YTSheetRow section:@"pl_speed"
                                            title:YTLoc(@"Аудиодорожка")
                                            value:nil
                                           action:^{ [weakSelf openMenuPage:3]; }]];
        }
        [options addObject:[YTSheetRow section:@"pl_comments"
                                        title:YTLoc(@"Субтитры")
                                        value:nil
                                       action:^{ [weakSelf openMenuPage:4]; }]];
        [options addObject:[YTSheetRow command:@"pl_fullscreen"
                                        title:(_fillsScreen
            ? YTLoc(@"Вписать кадр целиком")
            : YTLoc(@"Растянуть кадр по экрану"))
                                       action:^{
            [weakSelf toggleFillsScreen];
        }]];
        [options addObject:[YTSheetRow command:@"pl_reload"
                                        title:YTLoc(@"Перезагрузить видео")
                                       action:^{ [weakSelf reloadStream]; }]];
        [options addObject:[YTSheetRow command:@"pl_quality"
                                        title:YTLoc(@"Статистика для сисадминов")
                                       action:^{ [weakSelf toggleStats]; }]];
    } else {
        NSInteger back = (_menuPage == 5) ? 4 : 0;
        [options addObject:[YTSheetRow back:^{ [weakSelf openMenuPage:back]; }]];
    }
    if (_menuPage == 1) {
        [options addObject:[YTSheetRow choice:YTLoc(@"Авто")
                                       picked:(_pickedHeight == 0)
                                       action:^{ [weakSelf pickHeight:0]; }]];
        NSInteger playing = [self playingHeight];
        for (NSNumber *number in [[_heights reverseObjectEnumerator] allObjects]) {
            NSInteger height = [number integerValue];
            NSInteger frames = [YTStreams framesForHeight:height];
            NSString *title = (frames > 30)
                ? [NSString stringWithFormat:@"%ldp%ld", (long)height, (long)frames]
                : [NSString stringWithFormat:@"%ldp", (long)height];
            if ([YTStreams isBeyondDevice:height]) {
                title = [title stringByAppendingString:YTLoc(@" — может не пойти")];
            }
            if (height == playing) {
                title = [NSString stringWithFormat:@"%@ · %@", title, YTLoc(@"сейчас")];
            }
            [options addObject:[YTSheetRow choice:title
                                           picked:(height == _pickedHeight)
                                           action:^{ [weakSelf pickHeight:height]; }]];
        }
        NSArray *hidden = [YTStreams sixtyOnlyHeights];
        if ([hidden count] > 0 && [YTStreams prefersThirtyFrames]) {
            NSMutableArray *names = [NSMutableArray array];
            for (NSNumber *tier in [[hidden reverseObjectEnumerator] allObjects]) {
                [names addObject:[NSString stringWithFormat:@"%ldp",
                    (long)[tier integerValue]]];
            }
            [options addObject:[YTSheetRow note:[NSString stringWithFormat:
                YTLoc(@"Нет %@? У этого ролика такое качество есть только "
                      @"в 60 кадрах. Включите «60 кадров» в настройках, если "
                      @"устройство его потянет."),
                [names componentsJoinedByString:@", "]]]];
        }
    }
    if (_menuPage == 2) {
        NSMutableArray *rates = [NSMutableArray arrayWithObjects:
            [NSNumber numberWithFloat:0.25f], [NSNumber numberWithFloat:0.5f],
            [NSNumber numberWithFloat:0.75f], [NSNumber numberWithFloat:1.0f], nil];
        BOOL faster = [self canPlayFaster];
        if (faster) {
            [rates addObjectsFromArray:[NSArray arrayWithObjects:
                [NSNumber numberWithFloat:1.25f], [NSNumber numberWithFloat:1.5f],
                [NSNumber numberWithFloat:1.75f], [NSNumber numberWithFloat:2.0f], nil]];
        }
        for (NSNumber *number in rates) {
            float rate = [number floatValue];
            [options addObject:[YTSheetRow choice:[self titleForRate:rate]
                                           picked:(rate == _rate)
                                           action:^{ [weakSelf pickRate:rate]; }]];
        }
        if (!faster && ![[YTHlsProxy shared] isLive] &&
            [[_player currentItem] status] == AVPlayerItemStatusReadyToPlay) {
            [options addObject:[YTSheetRow choice:YTLoc(@"Быстрее 1× этот поток не идёт")
                                           picked:NO action:nil]];
        }
    }
    if (_menuPage == 3) {
        NSArray *tracks = [self audioTracks];
        if ([tracks count] == 0) {
            [options addObject:[YTSheetRow choice:YTLoc(@"Другой озвучки нет")
                                           picked:NO action:nil]];
        }
        for (NSDictionary *track in tracks) {
            NSString *identifier = [track objectForKey:@"id"];
            BOOL picked = ([_audioTrack length] == 0)
                ? [[track objectForKey:@"default"] boolValue]
                : [identifier isEqualToString:_audioTrack];
            [options addObject:[YTSheetRow choice:[track objectForKey:@"title"]
                                           picked:picked
                                           action:^{ [weakSelf pickAudioTrack:identifier]; }]];
        }
    }
    if (_menuPage == 4) {
        if ([_subtitleTracks count] == 0) {
            [options addObject:[YTSheetRow choice:YTLoc(@"У этого ролика их нет")
                                           picked:NO action:nil]];
        } else {
            [options addObject:[YTSheetRow choice:YTLoc(@"Выключены")
                                           picked:(_subtitleTrack == nil)
                                           action:^{ [weakSelf pickSubtitles:nil]; }]];
            for (YTSubtitleTrack *track in _subtitleTracks) {
                [options addObject:[YTSheetRow choice:[track displayName]
                                               picked:(track == _subtitleTrack)
                                               action:^{ [weakSelf pickSubtitles:track]; }]];
            }
            [options addObject:[YTSheetRow section:@"pl_speed"
                                            title:YTLoc(@"Сдвиг по времени")
                                            value:[self subtitleOffsetTitle]
                                           action:^{ [weakSelf openMenuPage:5]; }]];
        }
    }
    if (_menuPage == 5) {
        [options addObject:[YTSheetRow command:@"pl_skip"
                                         title:YTLoc(@"Раньше на 0,25 с")
                                        action:^{ [weakSelf nudgeSubtitles:0.25]; }]];
        [options addObject:[YTSheetRow command:@"pl_back"
                                         title:YTLoc(@"Позже на 0,25 с")
                                        action:^{ [weakSelf nudgeSubtitles:-0.25]; }]];
        [options addObject:[YTSheetRow command:@"pl_reload"
                                         title:YTLoc(@"Вернуть обычный (+2,00 с)")
                                        action:^{ [weakSelf setSubtitleOffset:2.0]; }]];
        [options addObject:[YTSheetRow choice:[self subtitleOffsetTitle]
                                       picked:NO action:nil]];
    }
    [_menu setTitle:(_menuPage == 0 ? nil : [self menuPageTitle]) rows:options];
}
- (void)toggleStats {
    [self hideMenu];
    BOOL show = [_stats isHidden];
    [_stats setHidden:!show];
    if (show) {
        [_stats start];
    } else {
        [_stats stop];
    }
}
- (void)reloadStream {
    [self hideMenu];
    [self pickHeight:_pickedHeight force:YES];
}
- (void)sabrLost {
    if (![NSThread isMainThread]) {
        [self performSelectorOnMainThread:@selector(sabrLost)
                               withObject:nil
                            waitUntilDone:NO];
        return;
    }
    if (_sabrFellBack || _playerJson == nil || _formats != nil) {
        return;
    }
    NSArray *ready = [YTStreams formatsFrom:_playerJson];
    if ([ready count] == 0) {
        NSLog(@"[YouTube/Плеер] Подача потеряна, а готовых адресов в ответе нет");
        return;
    }
    _sabrFellBack = YES;
    _formats = ready;
    _heights = [YTStreams heightsIn:ready];
    NSLog(@"[YouTube/Плеер] Подача потеряна — доигрываем готовыми адресами "
          @"(дорожек %lu, с %.1f с)",
          (unsigned long)[ready count], [self currentSeconds]);
    [self pickHeight:_pickedHeight force:YES];
}
- (void)sabrRefusedPick {
    if (![NSThread isMainThread]) {
        [self performSelectorOnMainThread:@selector(sabrRefusedPick)
                               withObject:nil
                            waitUntilDone:NO];
        return;
    }
    if (_sabrFellBack || _formats != nil || _pickedHeight <= 0 ||
        [[YTHlsProxy shared] isLive]) {
        return;
    }
    _sabrFellBack = YES;
    NSString *videoId = _videoId;
    NSInteger wanted = _pickedHeight;
    YTAsync(^{
        NSDictionary *plain = [YTApi androidVrPlayerResponse:videoId];
        NSArray *ready = [YTStreams formatsFrom:plain];
        NSArray *heights = [YTStreams heightsIn:ready];
        YTMain(^{
            if (![_videoId isEqualToString:videoId]) {
                return;
            }
            if (![heights containsObject:[NSNumber numberWithInteger:wanted]]) {
                NSLog(@"[YouTube/Плеер] Готовых адресов %ldp нет — остаёмся на подаче",
                      (long)wanted);
                return;
            }
            _formats = ready;
            _heights = heights;
            NSLog(@"[YouTube/Плеер] Сервер не дал %ldp подачей — играем готовыми "
                  @"адресами с %.1f с", (long)wanted, [self currentSeconds]);
            [self pickHeight:wanted force:YES];
        });
    });
}
- (NSString *)menuPageTitle {
    switch (_menuPage) {
        case 1:  return YTLoc(@"Качество");
        case 2:  return YTLoc(@"Скорость воспроизведения");
        case 3:  return YTLoc(@"Аудиодорожка");
        case 4:  return YTLoc(@"Субтитры");
        case 5:  return YTLoc(@"Сдвиг субтитров");
        default: return YTLoc(@"Настройки");
    }
}
- (NSInteger)playingHeight {
    return (_formats == nil) ? [YTStreams sabrPlayingHeight] : _readyHeight;
}
- (NSString *)qualityTitle {
    NSString *picked = (_pickedHeight > 0)
        ? [NSString stringWithFormat:@"%ldp", (long)_pickedHeight]
        : YTLoc(@"Авто");
    NSInteger playing = [self playingHeight];
    if (playing <= 0 || playing == _pickedHeight) {
        return picked;
    }
    return [NSString stringWithFormat:@"%@ · %ldp", picked, (long)playing];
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
    for (NSDictionary *track in [YTStreams sabrAudioTracks]) {
        BOOL picked = ([_audioTrack length] == 0)
            ? [[track objectForKey:@"default"] boolValue]
            : [[track objectForKey:@"id"] isEqualToString:_audioTrack];
        if (picked) {
            return [track objectForKey:@"title"];
        }
    }
    return YTLoc(@"По умолчанию");
}
- (NSString *)captionTitle {
    return YTLoc(@"Выключены");
}
- (void)openMenuPage:(NSInteger)page {
    _menuPage = page;
    [self buildMenu];
    [[self view] setNeedsLayout];
}
- (void)resumeAtChosenRate {
    _meantToPlay = YES;
    [self playAtChosenRate];
}
- (void)playAtChosenRate {
    if (_rate > 0 && _rate != 1.0f && (_rate < 1.0f || [self canPlayFaster])) {
        [_player setRate:_rate];
        return;
    }
    [_player play];
}
- (void)applyFastRate {
    if (_player == nil || _rate <= 1.0f) {
        return;
    }
    if ([self canPlayFaster]) {
        if ([_player rate] > 0) {
            [_player setRate:_rate];
        }
        return;
    }
    NSLog(@"[YouTube/Плеер] Этот поток быстрее 1× не идёт "
          @"(canPlayFastForward = NO) — играем 1×");
    _rate = 1.0f;
    [self showNotice:YTLoc(@"Быстрее 1× этот поток не идёт")];
}
- (BOOL)canPlayFaster {
    AVPlayerItem *item = [_player currentItem];
    if (item == nil || [[YTHlsProxy shared] isLive]) {
        return NO;
    }
    return [item canPlayFastForward];
}
- (void)pickRate:(float)rate {
    [self hideMenu];
    _rate = rate;
    NSLog(@"[YouTube/Плеер] Скорость: %@", [self titleForRate:rate]);
    if ([_player rate] > 0) {
        _meantToPlay = YES;
        [_player setRate:rate];
        [self performSelector:@selector(checkRate) withObject:nil afterDelay:2.0];
    }
}
- (void)checkRate {
    if (_player == nil) {
        return;
    }
    float now = [_player rate];
    if (now == 0) {
        NSLog(@"[YouTube/Плеер] Через 2 с после смены скорости плеер стоит "
              @"(заказано %.2f)", _rate);
        if (_rate > 1.0f && _meantToPlay && !_finished &&
            ![[_player currentItem] isPlaybackBufferEmpty]) {
            _rate = 1.0f;
            [_player play];
            [self showNotice:YTLoc(@"Быстрее 1× этот поток не идёт")];
            NSLog(@"[YouTube/Плеер] Ускорение не взялось — вернули 1×");
        }
        return;
    }
    if (fabsf(now - _rate) > 0.01f) {
        NSLog(@"[YouTube/Плеер] Скорость не удержалась: заказано %.2f, идёт %.2f",
              _rate, now);
    }
}
- (void)hideMenu {
    [_menu close];
}
- (NSArray *)audioTracks {
    NSArray *fromSabr = [YTStreams sabrAudioTracks];
    if ([fromSabr count] > 1) {
        return fromSabr;
    }
    return [YTStreams audioTracksIn:[YTStreams formatsFrom:_playerJson]];
}
- (void)pickAudioTrack:(NSString *)identifier {
    [self hideMenu];
    if ([identifier isEqualToString:_audioTrack]) {
        return;
    }
    _audioTrack = [identifier copy];
    NSLog(@"[YouTube/Плеер] Озвучка: %@", identifier);
    [self pickHeight:_pickedHeight force:YES];
}
- (void)pickHeight:(NSInteger)height {
    [self pickHeight:height force:NO];
}
- (void)pickHeight:(NSInteger)height force:(BOOL)force {
    [self hideMenu];
    if (height == _pickedHeight && !force) {
        return;
    }
    _pickedHeight = height;
    if ([YTStreams isBeyondDevice:height]) {
        NSLog(@"[YouTube/Плеер] Выбрано %ldp — выше меры устройства (%ldp); "
              @"возможен звук без картинки",
              (long)height, (long)[YTStreams deviceMaxHeight]);
        [self showNotice:YTLocF(@"%ldp — выше меры устройства, может не пойти",
                                (long)height)];
    }
    NSTimeInterval resume = [self currentSeconds];
    _awaitingSeek = YES;
    _seekTarget = resume;
    NSArray *formats = _formats;
    NSInteger cap = (height > 0) ? height : _maxHeight;
    [self teardownPlayer];
    [_busy start];
    YTAsync(^{
        NSString *url = nil;
        if (formats == nil && _playerJson != nil) {
            YTSabr *sabr = [YTStreams sabrFor:_playerJson
                                    maxHeight:cap
                                   audioTrack:_audioTrack
                                        exact:(height > 0)];
            if (sabr != nil) {
                url = [[YTHlsProxy shared] openWithSabr:sabr];
            }
        } else {
            YTFormat *video = [YTStreams chooseVideo:formats maxHeight:cap];
        YTFormat *audio = [YTStreams chooseAudio:formats
                                  preferredTrack:_audioTrack];
            _readyHeight = [video qualityTier];
            url = [[YTHlsProxy shared] openWithVideo:video audio:audio];
        }
        YTMain(^{
            if (url == nil) {
                [_busy stop];
                [_status setText:YTLoc(@"Поток не собрался")];
                return;
            }
            [self startPlayer:url];
            if (resume > 1) {
                [_player seekToTime:CMTimeMakeWithSeconds(resume, 600)];
            } else {
                _awaitingSeek = NO;
            }
        });
    });
}
- (void)releaseColumnImages {
    if (!_fullscreenMode || _columnReleased || !YTTightMemory()) {
        return;
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(restoreNextColumnImage)
                                               object:nil];
    _columnRestoring = nil;
    _columnReleased = YES;
    for (YTVideoCard *card in _relatedCards) {
        [card releaseImages];
    }
    [self dropQueueThumbsWhere:^BOOL(CGRect frame) { return YES; }];
    YTLogWriteNow(@"[YouTube/Плеер] Полный экран: превью похожих отпущены (%lu), занято %.0f МБ",
                  (unsigned long)[_relatedCards count], YTResidentMegabytes());
}
static BOOL YTEagerPageImages(void) {
    return [[NSUserDefaults standardUserDefaults] boolForKey:@"YTEagerPageImages"];
}
- (void)pageImageZones:(CGRect *)near keep:(CGRect *)keep {
    UIScrollView *host = (UIScrollView *)[self listHost];
    CGRect visible = CGRectMake([host contentOffset].x, [host contentOffset].y,
                                [host bounds].size.width, [host bounds].size.height);
    CGFloat screen = visible.size.height;
    *near = CGRectInset(visible, 0, -screen);
    *keep = CGRectInset(visible, 0, -(YTTightMemory() ? 1.5 : 2.5) * screen);
}
- (void)dropQueueThumbsWhere:(BOOL (^)(CGRect frame))condition {
    for (NSUInteger i = 0; i < [_queueRows count] && i < [_queueThumbs count]; i++) {
        if (![_queueThumbsShown containsIndex:i] ||
            !condition([[_queueRows objectAtIndex:i] frame])) {
            continue;
        }
        YTRoundedImageView *thumb = [[_queueThumbs objectAtIndex:i] objectAtIndex:0];
        [thumb dropContents];
        [YTImageLoader loadInto:thumb url:nil targetWidth:104];
        [_queueThumbsShown removeIndex:i];
    }
}
- (void)updatePageImages {
    if (_fullscreenMode || YTEagerPageImages()) {
        return;
    }
    CGRect near, keep;
    [self pageImageZones:&near keep:&keep];
    if (CGRectIsEmpty(near)) {
        return;
    }
    BOOL staggering = (_columnRestoring != nil);
    for (YTVideoCard *card in _relatedCards) {
        if ([card isHidden]) {
            continue;
        }
        if (CGRectIntersectsRect([card frame], near)) {
            if (!staggering) {
                [card restoreImages];
            }
        } else if (!CGRectIntersectsRect([card frame], keep)) {
            [card releaseImages];
        }
    }
    for (NSUInteger i = 0; i < [_queueRows count] && i < [_queueThumbs count]; i++) {
        if ([_queueThumbsShown containsIndex:i] ||
            !CGRectIntersectsRect([[_queueRows objectAtIndex:i] frame], near)) {
            continue;
        }
        NSArray *pair = [_queueThumbs objectAtIndex:i];
        [YTImageLoader loadInto:[pair objectAtIndex:0] url:[pair objectAtIndex:1] targetWidth:104];
        [_queueThumbsShown addIndex:i];
    }
    [self dropQueueThumbsWhere:^BOOL(CGRect frame) {
        return !CGRectIntersectsRect(frame, keep);
    }];
}
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView == _page || scrollView == _side) {
        [self updatePageImages];
    }
}
- (void)memoryCensus:(NSNotification *)note {
    NSUInteger related = 0;
    NSUInteger shown = 0;
    NSUInteger bytes = 0;
    for (YTVideoCard *card in _relatedCards) {
        bytes += [card imageBytes];
        if ([card isHidden]) {
            continue;
        }
        related++;
        if ([card hasImages]) {
            shown++;
        }
    }
    for (NSArray *pair in _queueThumbs) {
        bytes += [(YTRoundedImageView *)[pair objectAtIndex:0] contentsBytes];
    }
    [[[note userInfo] objectForKey:YTMemoryCensusNotesKey] addObject:
        [NSString stringWithFormat:@"страница %@: похожих %lu (с картинками %lu), "
                                   @"очередь %lu (с картинками %lu), кадры на слоях %.1f МБ%@",
         _videoId, (unsigned long)related, (unsigned long)shown,
         (unsigned long)[_queueRows count], (unsigned long)[_queueThumbsShown count],
         bytes / 1048576.0, _fullscreenMode ? @", полный экран" : @""]];
}
#ifndef YT_NO_LOG
- (void)debugScroll:(NSNotification *)note {
    UIScrollView *host = (UIScrollView *)[self listHost];
    CGFloat limit = MAX((CGFloat)0, [host contentSize].height - [host bounds].size.height);
    CGFloat y = MIN(limit, MAX((CGFloat)0, [[note object] floatValue]));
    [host setContentOffset:CGPointMake(0, y) animated:NO];
    NSLog(@"[YouTube/Отладка] Прокрутка списка на %.0f (из %.0f)", y, limit);
}
#endif
- (void)censusAfterRelated {
    YTMemoryCensusNow(@"похожие разложены");
}
static CGFloat YTCardDistance(UIView *card, CGRect visible) {
    CGRect frame = [card frame];
    if (CGRectIntersectsRect(frame, visible)) {
        return 0;
    }
    return MIN(fabs(CGRectGetMinY(frame) - CGRectGetMaxY(visible)),
               fabs(CGRectGetMaxY(frame) - CGRectGetMinY(visible)));
}
- (void)restoreColumnImages {
    if (!_columnReleased) {
        return;
    }
    _columnReleased = NO;
    UIScrollView *host = (UIScrollView *)[self listHost];
    CGRect visible = CGRectMake([host contentOffset].x, [host contentOffset].y,
                                [host bounds].size.width, [host bounds].size.height);
    CGRect near, keep;
    [self pageImageZones:&near keep:&keep];
    NSMutableArray *wanted = [NSMutableArray array];
    for (YTVideoCard *card in _relatedCards) {
        if (![card isHidden] && (YTEagerPageImages() || CGRectIntersectsRect([card frame], near))) {
            [wanted addObject:card];
        }
    }
    _columnRestoring = [[wanted sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
        CGFloat left = YTCardDistance(a, visible);
        CGFloat right = YTCardDistance(b, visible);
        return (left < right) ? NSOrderedAscending
             : (left > right) ? NSOrderedDescending : NSOrderedSame;
    }] mutableCopy];
    YTLogWriteNow(@"[YouTube/Плеер] Выход из полного экрана: превью возвращаем по одной (%lu), "
                  @"занято %.0f МБ", (unsigned long)[_columnRestoring count], YTResidentMegabytes());
    [self performSelector:@selector(restoreNextColumnImage) withObject:nil afterDelay:0.3];
}
- (void)restoreNextColumnImage {
    if ([_columnRestoring count] == 0) {
        _columnRestoring = nil;
        [self updatePageImages];
        return;
    }
    YTVideoCard *card = [_columnRestoring objectAtIndex:0];
    [_columnRestoring removeObjectAtIndex:0];
    [card restoreImages];
    [self performSelector:@selector(restoreNextColumnImage) withObject:nil afterDelay:0.12];
}
- (void)fullscreenTapped {
    _fullscreenMode = !_fullscreenMode;
    if (_fullscreenMode) {
        [self releaseColumnImages];
    } else {
        [self restoreColumnImages];
    }
    if (!_fullscreenMode) {
        [self setFillsScreen:NO];
        [self resetZoom];
    }
    [_fullscreen setImage:YTDarkIcon(_fullscreenMode ? @"pl_exit_fullscreen" : @"pl_fullscreen")
                 forState:UIControlStateNormal];
    [_fullscreenTitle setHidden:!_fullscreenMode];
    [_fullscreenAuthor setHidden:!_fullscreenMode];
    [_minimize setHidden:_fullscreenMode];
    [[UIApplication sharedApplication]
        setStatusBarHidden:_fullscreenMode
             withAnimation:UIStatusBarAnimationFade];
    [[self view] setNeedsLayout];
    [self showControls];
}
- (void)willRotateToInterfaceOrientation:(UIInterfaceOrientation)orientation
                                duration:(NSTimeInterval)duration {
    [super willRotateToInterfaceOrientation:orientation duration:duration];
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad
        || ![YTSettings autoFullscreenInLandscape]) {
        return;
    }
    BOOL landscape = UIInterfaceOrientationIsLandscape(orientation);
    if (landscape != _fullscreenMode) {
        [self fullscreenTapped];
    }
}
- (NSArray *)chaptersIn:(NSString *)text {
    if ([text length] == 0) {
        return nil;
    }
    NSMutableArray *chapters = [NSMutableArray array];
    for (NSString *line in [text componentsSeparatedByCharactersInSet:
             [NSCharacterSet newlineCharacterSet]]) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]];
        NSArray *parts = [[[trimmed componentsSeparatedByString:@" "] objectAtIndex:0]
            componentsSeparatedByString:@":"];
        if ([parts count] < 2 || [parts count] > 3) {
            continue;
        }
        NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
        NSTimeInterval seconds = 0;
        BOOL good = YES;
        for (NSString *part in parts) {
            if ([part length] == 0 || [part length] > 2 ||
                [[part stringByTrimmingCharactersInSet:digits] length] > 0) {
                good = NO;
                break;
            }
            seconds = seconds * 60 + [part integerValue];
        }
        if (!good || seconds < 0) {
            continue;
        }
        NSString *title = [trimmed substringFromIndex:
            [[[trimmed componentsSeparatedByString:@" "] objectAtIndex:0] length]];
        title = [title stringByTrimmingCharactersInSet:
            [NSCharacterSet characterSetWithCharactersInString:@" \t-–—:|.()"]];
        [chapters addObject:[NSDictionary dictionaryWithObjectsAndKeys:
            [NSNumber numberWithDouble:seconds], @"start",
            title != nil ? title : @"", @"title",
            nil]];
    }
    if ([chapters count] < 2) {
        return nil;
    }
    NSLog(@"[YouTube/Плеер] Глав в описании: %lu", (unsigned long)[chapters count]);
    return chapters;
}
- (void)showPreviewAt:(NSTimeInterval)seconds x:(CGFloat)x {
    if (_storyboard == nil) {
        return;
    }
    YTStoryboardFrame *frame = [_storyboard frameAt:seconds];
    if (frame == nil || frame.width <= 0) {
        return;
    }
    CGFloat scale = 128.0f / (CGFloat)frame.width;
    CGFloat boxWidth = round(frame.width * scale);
    CGFloat boxHeight = round(frame.height * scale);
    CGRect box = [_track frame];
    CGFloat left = x - boxWidth / 2;
    if (left < box.origin.x) { left = box.origin.x; }
    if (left + boxWidth > CGRectGetMaxX(box)) {
        left = CGRectGetMaxX(box) - boxWidth;
    }
    CGFloat top = CGRectGetMinY(box) - boxHeight - 26;
    [_previewBox setFrame:CGRectMake(left, top, boxWidth, boxHeight)];
    [_previewBox setHidden:NO];
    [_previewTime setFrame:CGRectMake(left, top + boxHeight + 2, boxWidth, 16)];
    [_previewTime setText:[self clock:seconds]];
    [_previewTime setHidden:NO];
    id sheet = [_sheets objectForKey:frame.sheet];
    if (![sheet isKindOfClass:[UIImage class]]) {
        [self fetchSheet:frame.sheet];
        return;
    }
    UIImage *image = (UIImage *)sheet;
    [_previewImage setFrame:CGRectMake(-frame.column * boxWidth,
                                       -frame.row * boxHeight,
                                       image.size.width * scale,
                                       image.size.height * scale)];
    [_previewImage setImage:image];
}
- (void)fetchSheet:(NSString *)url {
    if (_sheets == nil) {
        _sheets = [NSMutableDictionary dictionary];
    }
    if ([_sheets objectForKey:url] != nil) {
        return;
    }
    [_sheets setObject:[NSNull null] forKey:url];
    NSInteger generation = [_loadGeneration current];
    YTAsync(^{
        NSData *data = [NSData dataWithContentsOfURL:[NSURL URLWithString:url]];
        UIImage *image = [data length] > 0 ? [UIImage imageWithData:data] : nil;
        YTMain(^{
            if (![_loadGeneration isCurrent:generation] || image == nil) {
                [_sheets removeObjectForKey:url];
                return;
            }
            [_sheets setObject:image forKey:url];
        });
    });
}
- (void)hidePreview {
    [_previewBox setHidden:YES];
    [_previewTime setHidden:YES];
}
- (void)scrubbed:(UIPanGestureRecognizer *)gesture {
    CGPoint point = [gesture locationInView:_overlay];
    CGRect box = [_track frame];
    if ([gesture state] == UIGestureRecognizerStateBegan) {
        _seeking = (point.y > CGRectGetMinY(box) - 22);
        if (!_seeking) {
            return;
        }
    }
    if (!_seeking || _duration <= 0) {
        return;
    }
    double share = (point.x - box.origin.x) / box.size.width;
    if (share < 0) { share = 0; }
    if (share > 1) { share = 1; }
    NSTimeInterval target = _duration * share;
    [_time setText:[self timeTextAt:target]];
    [self layoutTimePill];
    [self placeProgress:share];
    [self showPreviewAt:target x:point.x];
    if ([gesture state] == UIGestureRecognizerStateEnded ||
        [gesture state] == UIGestureRecognizerStateCancelled) {
        [self hidePreview];
        _seeking = NO;
        [self seekTo:target];
        [self scheduleHide];
    }
}
#pragma mark Фон
- (void)enteredBackground {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(checkSurface)
                                               object:nil];
    [_playerLayer setPlayer:nil];
    _surfaceDetached = YES;
    [self holdBackgroundTime];
}
- (void)reviveProxy {
    if ([[YTHlsProxy shared] reviveListenerKeepingPort]) {
        return;
    }
    NSLog(@"[YouTube/Плеер] Прокси после сна на другом порту — пересобираем "
          @"с %.1f с", [self currentSeconds]);
    [self pickHeight:_pickedHeight force:YES];
}
- (void)holdBackgroundTime {
    UIApplication *application = [UIApplication sharedApplication];
    if (![application respondsToSelector:@selector(beginBackgroundTaskWithExpirationHandler:)]) {
        return;
    }
    [self releaseBackgroundTime];
    __weak YTPlayerViewController *weakSelf = self;
    _backgroundTask = [application beginBackgroundTaskWithExpirationHandler:^{
        [weakSelf releaseBackgroundTime];
    }];
}
- (void)releaseBackgroundTime {
    UIApplication *application = [UIApplication sharedApplication];
    if (_backgroundTask == UIBackgroundTaskInvalid ||
        ![application respondsToSelector:@selector(endBackgroundTask:)]) {
        return;
    }
    [application endBackgroundTask:_backgroundTask];
    _backgroundTask = UIBackgroundTaskInvalid;
}
- (void)enteredForeground {
    [self releaseBackgroundTime];
    if (!_surfaceDetached || _player == nil || _videoHost == nil) {
        return;
    }
    [self reviveProxy];
    _surfaceDetached = NO;
    _surfaceReturn = CFAbsoluteTimeGetCurrent();
    [_playerLayer setPlayer:_player];
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(checkSurface)
                                               object:nil];
    [self performSelector:@selector(checkSurface) withObject:nil afterDelay:0.25];
    if (_meantToPlay && !_finished && [_player rate] <= 0) {
        NSLog(@"[YouTube/Плеер] Вернулись из фона на паузе — продолжаем");
        [self resumeAtChosenRate];
    }
}
- (void)checkSurface {
    if (_player == nil || _videoHost == nil) {
        return;
    }
    NSTimeInterval spent = (CFAbsoluteTimeGetCurrent() - _surfaceReturn) * 1000.0;
    if (_playerLayer != nil && [_playerLayer isReadyForDisplay]) {
        NSLog(@"[YouTube/Плеер] Вернулись из фона — картинка на месте, %.0f мс",
              spent);
        return;
    }
    [_playerLayer removeFromSuperlayer];
    _playerLayer = [AVPlayerLayer playerLayerWithPlayer:_player];
    [_playerLayer setVideoGravity:[self videoGravity]];
    [_playerLayer setFrame:[_videoHost bounds]];
    [[_videoHost layer] addSublayer:_playerLayer];
    NSLog(@"[YouTube/Плеер] Вернулись из фона — слой был пуст, пересобран "
          @"(ждали %.0f мс)", spent);
}
#pragma mark Раскладка
static const CGFloat YTSplitLeftShare = 0.62;
- (BOOL)wantsSplitIn:(CGRect)bounds {
    if (_fullscreenMode) {
        return NO;
    }
    if ([[UIDevice currentDevice] userInterfaceIdiom] != UIUserInterfaceIdiomPad) {
        return NO;
    }
    return bounds.size.width > bounds.size.height;
}
- (CGFloat)pageWidthIn:(CGRect)bounds {
    return [self wantsSplitIn:bounds]
        ? floor(bounds.size.width * YTSplitLeftShare)
        : bounds.size.width;
}
- (void)applySplit:(BOOL)split {
    _split = split;
    UIView *host = [self listHost];
    [host addSubview:_chapterCard];
    [host addSubview:_chapterHeader];
    for (UIView *row in _chapterRows) {
        [host addSubview:row];
    }
    [host addSubview:_queueCard];
    [host addSubview:_queueHeader];
    for (UIView *row in _queueRows) {
        [host addSubview:row];
    }
    [host addSubview:_relatedTitle];
    for (UIView *card in _relatedCards) {
        [host addSubview:card];
    }
    NSLog(@"[YouTube/Плеер] Раскладка: %@", split ? @"две колонки" : @"одна");
}
- (UIView *)listHost {
    return _split ? (UIView *)_side : (UIView *)_page;
}
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGRect bounds = [[self view] bounds];
    if (_fullscreenMode) {
        [_page setHidden:YES];
        [_side setHidden:YES];
        [_columnDivider setHidden:YES];
        if ([_stage superview] != [self view]) {
            [[self view] addSubview:_stage];
        }
        [_stage setFrame:bounds];
        [self layoutStage];
        return;
    }
    [_page setHidden:NO];
    BOOL split = [self wantsSplitIn:bounds];
    if (split != _split) {
        [self applySplit:split];
    }
    CGFloat pageWidth = [self pageWidthIn:bounds];
    CGFloat top = YTStatusBarHeight();
    CGFloat stageHeight = MIN(floor(pageWidth * 9.0 / 16.0), bounds.size.height / 2);
    [_stage setFrame:CGRectMake(0, top, pageWidth, stageHeight)];
    if (![_challenge isHidden]) {
        CGRect frame = [_stage frame];
        CGFloat textWidth = frame.size.width - 48;
        CGFloat textHeight = YTTextHeight([_gateLabel text], [_gateLabel font], textWidth, 0);
        CGFloat block = textHeight + 12 + 44;
        CGFloat blockTop = frame.origin.y + (frame.size.height - block) / 2;
        [_gateLabel setFrame:CGRectMake(24, blockTop, textWidth, textHeight)];
        [_challenge setFrame:CGRectMake((frame.size.width - 190) / 2,
                                        blockTop + textHeight + 12, 190, 44)];
        [[self view] bringSubviewToFront:_gateLabel];
        [[self view] bringSubviewToFront:_challenge];
    } else {
        [_gateLabel setFrame:CGRectZero];
        [_challenge setFrame:CGRectZero];
    }
    [self layoutStage];
    if ([_stage superview] != _page) {
        [_page addSubview:_stage];
        [_page sendSubviewToBack:_stage];
    }
    [_page setFrame:CGRectMake(0, top, pageWidth, bounds.size.height - top)];
    [_stage setFrame:CGRectMake(0, 0, pageWidth, stageHeight)];
    [self layoutPage:pageWidth top:stageHeight];
    [_side setHidden:!_split];
    [_columnDivider setHidden:!_split];
    if (!_split) {
        [self updatePageImages];
        return;
    }
    [_side setBackgroundColor:[YTTheme background]];
    [_columnDivider setBackgroundColor:[YTTheme divider]];
    CGFloat right = bounds.size.width - pageWidth;
    [_columnDivider setFrame:CGRectMake(pageWidth, top, 0.5, bounds.size.height - top)];
    [_side setFrame:CGRectMake(pageWidth + 0.5, top,
                               right - 0.5, bounds.size.height - top)];
    CGFloat y = 12;
    y = [self layoutChaptersAt:y width:right - 0.5];
    y = [self layoutQueueAt:y width:right - 0.5];
    y = [self layoutRelatedAt:y width:right - 0.5];
    [_side setContentSize:CGSizeMake(right - 0.5, y + 24)];
    [self updatePageImages];
}
- (void)layoutStage {
    CGRect box = [_stage bounds];
    [_videoHost setFrame:box];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [_playerLayer setAffineTransform:CGAffineTransformIdentity];
    [_playerLayer setFrame:box];
    [CATransaction commit];
    [self applyZoom];
    [_overlay setFrame:box];
    [self layoutSubtitles];
    [_busy setFrame:CGRectMake(box.size.width / 2 - 28, box.size.height / 2 - 28, 56, 56)];
    [_minimize setFrame:CGRectMake(YTStageMargin, YTStageMargin,
                                   YTStageButton, YTStageButton)];
    [_settings setFrame:CGRectMake(box.size.width - YTStageMargin - YTStageButton,
                                   YTStageMargin, YTStageButton, YTStageButton)];
    [_stats setFrame:CGRectMake(YTStageMargin, YTStageMargin + YTStageButton + 4,
                                MIN(box.size.width - 2 * YTStageMargin, 480),
                                [_stats preferredHeight])];
    CGFloat titleWidth = box.size.width - 16 - 64;
    [_fullscreenTitle setFrame:CGRectMake(16, 10, titleWidth, 20)];
    [_fullscreenAuthor setFrame:CGRectMake(16, 32, titleWidth, 16)];
    [_playPause setFrame:CGRectMake(box.size.width / 2 - YTStageCenter / 2,
                                    box.size.height / 2 - YTStageCenter / 2,
                                    YTStageCenter, YTStageCenter)];
    CGFloat gap = 28;
    CGFloat sideTop = box.size.height / 2 - YTStageButton / 2;
    CGFloat playLeft = box.size.width / 2 - YTStageCenter / 2;
    [_rewind setFrame:CGRectMake(playLeft - gap - YTStageButton, sideTop,
                                 YTStageButton, YTStageButton)];
    [_forward setFrame:CGRectMake(playLeft + YTStageCenter + gap, sideTop,
                                  YTStageButton, YTStageButton)];
    [_rewindMark setFrame:CGRectMake(0, YTStageButton - 13, YTStageButton, 10)];
    [_forwardMark setFrame:CGRectMake(0, YTStageButton - 13, YTStageButton, 10)];
    CGFloat panelTop = box.size.height - YTBottomPanel;
    [_scrim setFrame:CGRectMake(0, panelTop, box.size.width, YTBottomPanel)];
    CGFloat rowTop = panelTop + 8;
    [_fullscreen setFrame:CGRectMake(box.size.width - 16 - YTStageButton,
                                     rowTop + (YTBottomRow - YTStageButton) / 2,
                                     YTStageButton, YTStageButton)];
    [self layoutTimePill];
    CGFloat trackRowTop = box.size.height - 8 - 20;
    [_track setFrame:CGRectMake(16, trackRowTop + (20 - YTTrackHeight) / 2,
                                box.size.width - 32, YTTrackHeight)];
    [self updateProgress];
}
- (void)layoutTimePill {
    CGRect box = [_stage bounds];
    CGSize text = [[_time text] sizeWithFont:[_time font]];
    CGFloat pillWidth = ceil(text.width) + 20;
    CGFloat pillHeight = ceil(text.height) + 10;
    CGFloat room = box.size.width - 16 - 16 - YTStageButton - 12;
    if (pillWidth > room) {
        pillWidth = room;
    }
    CGFloat panelTop = box.size.height - YTBottomPanel + 8;
    CGFloat y = panelTop + (YTBottomRow - pillHeight) / 2;
    [_timePill setFrame:CGRectMake(16, y, pillWidth, pillHeight)];
    [_time setFrame:CGRectMake(16, y, pillWidth, pillHeight)];
}
- (void)layoutPage:(CGFloat)width top:(CGFloat)top {
    CGFloat content = width - YTPageMargin * 2;
    CGFloat y = top + 12;
    CGFloat titleHeight = YTTextHeight([_title text], [_title font], content, 0);
    [_title setFrame:CGRectMake(YTPageMargin, y, content, titleHeight)];
    [_titleTouch setFrame:CGRectMake(0, y - 12, width, titleHeight + 24)];
    y += titleHeight + 12;
    CGSize subscribeText = [[_subscribeLabel text] sizeWithFont:[_subscribeLabel font]];
    CGFloat bellBlock = _subscribed ? (22 + 6 + 16 + 6) : 0;
    CGFloat subscribeWidth = ceil(subscribeText.width) + 28 + bellBlock;
    CGFloat subscribeHeight = ceil(subscribeText.height) + 14;
    CGFloat rowHeight = MAX(40, subscribeHeight);
    [_channelAvatar setFrame:CGRectMake(YTPageMargin, y + (rowHeight - 40) / 2, 40, 40)];
    CGFloat nameLeft = YTPageMargin + 40 + 12;
    CGFloat nameWidth = width - nameLeft - YTPageMargin - subscribeWidth - 8;
    CGFloat nameHeight = ceil([[_channelName font] lineHeight]);
    CGFloat subsHeight = ceil([[_channelSubs font] lineHeight]);
    CGFloat textBlock = nameHeight + 2 + subsHeight;
    CGFloat textTop = y + (rowHeight - textBlock) / 2;
    [_channelName setFrame:CGRectMake(nameLeft, textTop, nameWidth, nameHeight)];
    [_channelSubs setFrame:CGRectMake(nameLeft, textTop + nameHeight + 2,
                                      nameWidth, subsHeight)];
    CGRect subscribe = CGRectMake(width - YTPageMargin - subscribeWidth,
                                  y + (rowHeight - subscribeHeight) / 2,
                                  subscribeWidth, subscribeHeight);
    [_channelTouch setFrame:CGRectMake(YTPageMargin, y,
                                       subscribe.origin.x - YTPageMargin - 8, rowHeight)];
    [_subscribeFill setFrame:subscribe];
    [_subscribeTouch setFrame:subscribe];
    if (_subscribed) {
        CGRect text = subscribe;
        text.size.width -= bellBlock;
        [_subscribeLabel setFrame:text];
        CGFloat bellLeft = CGRectGetMaxX(text) - 8;
        CGFloat middle = subscribe.origin.y + (subscribeHeight - 22) / 2;
        [_bellIcon setFrame:CGRectMake(bellLeft, middle, 22, 22)];
        [_bellChevron setFrame:CGRectMake(bellLeft + 22 + 6,
                                          subscribe.origin.y + (subscribeHeight - 16) / 2,
                                          16, 16)];
    } else {
        [_subscribeLabel setFrame:subscribe];
    }
    y += rowHeight + 16;
    y += 2;
    CGFloat actionHeight = 20 + 16;   
    CGSize likeSize = [[_likeCount text] sizeWithFont:[_likeCount font]];
    CGFloat likeWidth = [[_likeCount text] length] > 0 ? ceil(likeSize.width) + 6 : 0;
    CGSize dislikeSize = [[_dislikeCount text] sizeWithFont:[_dislikeCount font]];
    CGFloat dislikeWidth = [[_dislikeCount text] length] > 0
        ? ceil(dislikeSize.width) + 6 : 0;
    CGFloat voteWidth = 16 + 20 + likeWidth + 8 + 0.75 + 8 + 20 + dislikeWidth + 16;
    CGSize shareSize = [[_shareLabel text] sizeWithFont:[_shareLabel font]];
    CGFloat shareWidth = 16 + 20 + 6 + ceil(shareSize.width) + 16;
    BOOL saves = ![_savePill isHidden];
    CGSize saveSize = [[_saveLabel text] sizeWithFont:[_saveLabel font]];
    CGFloat saveWidth = saves ? 16 + 20 + 6 + ceil(saveSize.width) + 16 : 0;
    CGSize downSize = [[_downloadLabel text] sizeWithFont:[_downloadLabel font]];
    CGFloat downText = [[_downloadLabel text] length] > 0 ? ceil(downSize.width) + 6 : 0;
    CGFloat downWidth = 16 + 20 + downText + 16;
    [_actionScroll setFrame:CGRectMake(0, y, width, actionHeight)];
    CGFloat left = YTPageMargin;
    [_votePill setFrame:CGRectMake(left, 0, voteWidth, actionHeight)];
    CGFloat x = left + 16;
    [_likeIcon setFrame:CGRectMake(x, 8, 20, 20)];
    [_likeTouch setFrame:CGRectMake(left, 0, 16 + 20 + likeWidth + 4, actionHeight)];
    x += 20;
    if (likeWidth > 0) {
        [_likeCount setFrame:CGRectMake(x + 6, (actionHeight - likeSize.height) / 2,
                                        likeWidth - 6, ceil(likeSize.height))];
    }
    x += likeWidth + 8;
    [_voteSeparator setFrame:CGRectMake(x, (actionHeight - 18) / 2, 0.75, 18)];
    x += 0.75 + 8;
    [_dislikeIcon setFrame:CGRectMake(x, 8, 20, 20)];
    [_dislikeTouch setFrame:CGRectMake(x - 8, 0, 20 + dislikeWidth + 24, actionHeight)];
    if (dislikeWidth > 0) {
        [_dislikeCount setFrame:CGRectMake(x + 20 + 6,
                                           (actionHeight - dislikeSize.height) / 2,
                                           dislikeWidth - 6, ceil(dislikeSize.height))];
    } else {
        [_dislikeCount setFrame:CGRectZero];
    }
    left += voteWidth + 8;
    [_sharePill setFrame:CGRectMake(left, 0, shareWidth, actionHeight)];
    [_shareTouch setFrame:CGRectMake(left, 0, shareWidth, actionHeight)];
    [_shareIcon setFrame:CGRectMake(left + 16, 8, 20, 20)];
    [_shareLabel setHidden:NO];
    [_shareLabel setFrame:CGRectMake(left + 16 + 20 + 6,
                                     (actionHeight - shareSize.height) / 2,
                                     ceil(shareSize.width), ceil(shareSize.height))];
    left += shareWidth + 8;
    if (saves) {
        [_savePill setFrame:CGRectMake(left, 0, saveWidth, actionHeight)];
        [_saveTouch setFrame:CGRectMake(left, 0, saveWidth, actionHeight)];
        [_saveIcon setFrame:CGRectMake(left + 16, 8, 20, 20)];
        [_saveLabel setFrame:CGRectMake(left + 16 + 20 + 6,
                                        (actionHeight - saveSize.height) / 2,
                                        ceil(saveSize.width), ceil(saveSize.height))];
        left += saveWidth + 8;
    }
    [_downloadPill setFrame:CGRectMake(left, 0, downWidth, actionHeight)];
    [_downloadTouch setFrame:CGRectMake(left, 0, downWidth, actionHeight)];
    [_downloadIcon setFrame:CGRectMake(left + 16, 8, 20, 20)];
    if (downText > 0) {
        [_downloadLabel setFrame:CGRectMake(left + 16 + 20 + 6,
                                            (actionHeight - downSize.height) / 2,
                                            ceil(downSize.width), ceil(downSize.height))];
    } else {
        [_downloadLabel setFrame:CGRectZero];
    }
    left += downWidth + YTPageMargin;
    [_actionScroll setContentSize:CGSizeMake(left, actionHeight)];
    CGFloat most = MAX((CGFloat)0, left - width);
    if ([_actionScroll contentOffset].x > most) {
        [_actionScroll setContentOffset:CGPointMake(most, 0)];
    }
    y += actionHeight + 16;
    if (![_commentsCard isHidden]) {
        CGFloat inner = content - 24;
        CGFloat headerHeight = ceil([[_commentsTitle font] lineHeight]);
        CGFloat authorHeight = ceil([[_commentAuthor font] lineHeight]);
        CGFloat textWidth = inner - 24 - 10;
        CGFloat textHeight = YTTextHeight([_commentText text], [_commentText font],
                                          textWidth, 2);
        CGFloat cardHeight = 12 + headerHeight + 8 + authorHeight + textHeight + 12;
        [_commentsCard setFrame:CGRectMake(YTPageMargin, y, content, cardHeight)];
        CGFloat left = YTPageMargin + 12;
        CGFloat cursor = y + 12;
        [_commentsTitle setFrame:CGRectMake(left, cursor, inner, headerHeight)];
        cursor += headerHeight + 8;
        [_commentAvatar setFrame:CGRectMake(left, cursor, 24, 24)];
        CGFloat timeWidth = 90;
        [_commentAuthor setFrame:CGRectMake(left + 34, cursor,
                                            textWidth - timeWidth - 6, authorHeight)];
        [_commentTime setFrame:CGRectMake(left + 34 + textWidth - timeWidth, cursor,
                                          timeWidth, authorHeight)];
        [_commentText setFrame:CGRectMake(left + 34, cursor + authorHeight,
                                          textWidth, textHeight)];
        [_commentsTouch setFrame:[_commentsCard frame]];
        [_commentsTouch setHidden:NO];
        y += cardHeight + 16;
    } else {
        [_commentsTouch setHidden:YES];
    }
    if (!_split) {
        y = [self layoutChaptersAt:y width:width];
        y = [self layoutQueueAt:y width:width];
        y = [self layoutRelatedAt:y width:width];
    }
    CGFloat statusHeight = YTTextHeight([_status text], [_status font], content, 0);
    [_status setFrame:CGRectMake(YTPageMargin, y, content, statusHeight)];
    y += statusHeight;
    [self finishPage:y];
}
- (CGFloat)layoutChaptersAt:(CGFloat)y width:(CGFloat)width {
    if ([_chapterCard isHidden]) {
        return y;
    }
    CGFloat content = width - YTPageMargin * 2;
    CGFloat inner = content - 24;
    CGFloat headerHeight = 40;
    CGFloat stampWidth = 52;
    CGFloat textLeft = stampWidth + 10;
    NSMutableArray *heights = [NSMutableArray array];
    CGFloat listHeight = 0;
    if (!_chaptersCollapsed) {
        for (YTTappableView *row in _chapterRows) {
            UILabel *name = [[row subviews] objectAtIndex:2];
            CGFloat textWidth = inner - 8 - textLeft;
            CGFloat height = YTTextHeight([name text], [name font], textWidth, 2);
            height = MAX(height, (CGFloat)20) + 16;
            [heights addObject:[NSNumber numberWithFloat:height]];
            listHeight += height;
        }
        if ([heights count] > 0) {
            listHeight += 10;
        }
    }
    CGFloat cardHeight = 12 + headerHeight + listHeight + 12;
    [_chapterCard setFrame:CGRectMake(YTPageMargin, y, content, cardHeight)];
    [_chapterCard setFillColor:[YTTheme surface]];
    [_chapterHeader setFrame:CGRectMake(YTPageMargin + 12, y + 12, inner, headerHeight)];
    [_chapterTitle setFrame:CGRectMake(0, 2, inner - 26, 18)];
    [_chapterNow setFrame:CGRectMake(0, 22, inner - 26, 16)];
    [_chapterChevron setImage:YTIcon(@"down_arrow")];
    [_chapterChevron setFrame:CGRectMake(inner - 18, (headerHeight - 18) / 2, 18, 18)];
    CGFloat rowY = y + 12 + headerHeight + 10;
    for (NSUInteger i = 0; i < [_chapterRows count]; i++) {
        YTTappableView *row = [_chapterRows objectAtIndex:i];
        [row setHidden:_chaptersCollapsed];
        if (_chaptersCollapsed) {
            continue;
        }
        CGFloat rowHeight = [[heights objectAtIndex:i] floatValue];
        [row setFrame:CGRectMake(YTPageMargin + 12 + 4, rowY, inner - 8, rowHeight)];
        NSArray *parts = [row subviews];
        if ([parts count] == 3) {
            UIView *stamp = [parts objectAtIndex:0];
            UILabel *time = [parts objectAtIndex:1];
            UILabel *name = [parts objectAtIndex:2];
            [stamp setFrame:CGRectMake(0, (rowHeight - 20) / 2, stampWidth, 20)];
            [time setFrame:CGRectMake(0, (rowHeight - 20) / 2, stampWidth, 20)];
            [name setFrame:CGRectMake(textLeft, 8,
                                      inner - 8 - textLeft, rowHeight - 16)];
        }
        rowY += rowHeight;
    }
    return y + cardHeight + 16;
}
- (CGFloat)layoutQueueAt:(CGFloat)y width:(CGFloat)width {
    CGFloat content = width - YTPageMargin * 2;
    if ([_queueCard isHidden]) {
        return y;
    }
    CGFloat inner = content - 24;
    CGFloat headerHeight = 40;
    CGFloat listHeight = 0;
    if (!_queueCollapsed) {
        listHeight = 10 + [_queueRows count] * (58 + 8 + 10);
    }
    CGFloat cardHeight = 12 + headerHeight + listHeight + 12;
    [_queueCard setFrame:CGRectMake(YTPageMargin, y, content, cardHeight)];
    [_queueCard setFillColor:[YTTheme surface]];
    [_queueHeader setFrame:CGRectMake(YTPageMargin + 12, y + 12, inner, headerHeight)];
    [_queueTitle setFrame:CGRectMake(0, 2, inner - 26, 18)];
    [_queuePosition setFrame:CGRectMake(0, 22, inner - 26, 16)];
    [_queueChevron setImage:YTIcon(@"down_arrow")];
    [_queueChevron setFrame:CGRectMake(inner - 18, (headerHeight - 18) / 2, 18, 18)];
    CGFloat rowY = y + 12 + headerHeight + 10;
    for (NSUInteger i = 0; i < [_queueRows count]; i++) {
        YTTappableView *row = [_queueRows objectAtIndex:i];
        [row setHidden:_queueCollapsed];
        if (_queueCollapsed) {
            continue;
        }
        CGFloat rowHeight = 58 + 8;
        [row setFrame:CGRectMake(YTPageMargin + 12 + 4, rowY, inner - 8, rowHeight)];
        NSArray *parts = [row subviews];
        if ([parts count] == 5) {
            UIView *thumb = [parts objectAtIndex:0];
            UILabel *name = [parts objectAtIndex:1];
            UILabel *author = [parts objectAtIndex:2];
            UIView *marker = [parts objectAtIndex:3];
            UIView *play = [parts objectAtIndex:4];
            [thumb setFrame:CGRectMake(0, 4, 104, 58)];
            CGFloat textLeft = 104 + 10;
            CGFloat textWidth = inner - 8 - textLeft;
            [name setFrame:CGRectMake(textLeft, 4, textWidth, 34)];
            [author setFrame:CGRectMake(textLeft, 41, textWidth, 16)];
            CGRect circle = CGRectMake((104 - 30) / 2, 4 + (58 - 30) / 2, 30, 30);
            [marker setFrame:circle];
            [play setFrame:CGRectMake(circle.origin.x + (30 - 15) / 2 + 1,
                                      circle.origin.y + (30 - 15) / 2, 15, 15)];
        }
        rowY += rowHeight + 10;
    }
    y += cardHeight + 16;
    return y;
}
- (CGFloat)layoutRelatedAt:(CGFloat)y width:(CGFloat)width {
    CGFloat content = width - YTPageMargin * 2;
    if ([_related count] > 0) {
        [_relatedTitle setHidden:NO];
        [_relatedTitle setFrame:CGRectMake(YTPageMargin, y, content, 20)];
        y += 20 + 12;
    } else {
        [_relatedTitle setHidden:YES];
    }
    for (NSUInteger i = 0; i < [_relatedCards count]; i++) {
        YTVideoCard *card = [_relatedCards objectAtIndex:i];
        if ([card isHidden] || i >= [_related count]) {
            continue;
        }
        CGFloat cardHeight = [YTVideoCard heightForWidth:content
                                                   item:[_related objectAtIndex:i]];
        [card setFrame:CGRectMake(YTPageMargin, y, content, cardHeight)];
        y += cardHeight + 16;
    }
    return y;
}
- (void)finishPage:(CGFloat)y {
    [_page setContentSize:CGSizeMake([_page bounds].size.width, y + 24)];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (_commentsSheet != nil && ![_commentsSheet isHidden]) {
        [_commentsSheet setFrame:[[self view] bounds]];
    }
    if ([_menu isOpen]) {
        [_menu setFrame:[[self view] bounds]];
    }
}
#pragma mark Жизненный цикл
- (void)cancelPendingStart {
    [_loadGeneration next];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    BOOL wasLent = _minimising;
    _minimising = NO;
    if (_player == nil && [YTMiniPlayer isActive] &&
        [[YTMiniPlayer videoId] isEqualToString:_videoId]) {
        _adopted = YES;
        [self adoptFromMini];
        return;
    }
    if (wasLent && _player == nil && _playerJson != nil) {
        NSLog(@"[YouTube/Плеер] Вернулись без плеера — поднимаем поток заново");
        [self pickHeight:_pickedHeight force:YES];
    }
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [[UIApplication sharedApplication] beginReceivingRemoteControlEvents];
    [self becomeFirstResponder];
    if (_player != nil) {
        [self showNowPlaying];
    }
}
- (void)viewWillDisappear:(BOOL)animated {
    [self stopLiveChat];
    [super viewWillDisappear:animated];
    [_hideTimer invalidate];
    _hideTimer = nil;
    [self stopStallWatch];
    if (_minimising) {
        return;
    }
    [self cancelPendingStart];
    [self teardownPlayer];
    [[YTHlsProxy shared] close];
    if (_fullscreenMode) {
        [[UIApplication sharedApplication] setStatusBarHidden:NO
                                                withAnimation:UIStatusBarAnimationNone];
    }
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
@end
