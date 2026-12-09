#import "YTMMiniPlayerBar.h"

#import "YTImageLoader.h"
#import "YTMAudioEngine.h"
#import "YTMModels.h"
#import "YTMetrics.h"
#import "YTRoundedImageView.h"
#import "YTTheme.h"
#import "YTUtil.h"

const CGFloat YTMMiniPlayerBarHeight = 60.0;

@implementation YTMMiniPlayerBar {
    YTTappableView *_tapBody;
    YTRoundedImageView *_artwork;
    UILabel *_titleLabel;
    UILabel *_artistLabel;

    YTTappableView *_prevBtn;
    UIImageView *_prevIcon;

    YTTappableView *_playBtn;
    UIImageView *_playIcon;
    YTLoadingRing *_spinner;

    YTTappableView *_nextBtn;
    UIImageView *_nextIcon;

    UIView *_divider;
    UIView *_progressTrack;
    UIView *_progressFill;
    NSString *_lastArtworkUrl;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }

    [self setBackgroundColor:[YTTheme surface]];

    _divider = [[UIView alloc] initWithFrame:CGRectZero];
    [_divider setBackgroundColor:[YTTheme divider]];
    [self addSubview:_divider];

    _tapBody = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_tapBody setHighlights:NO];
    [self addSubview:_tapBody];

    _artwork = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_artwork setCornerRadius:4];
    [_artwork setPlaceholderColor:[YTTheme surfaceAlt]];
    [_artwork setUserInteractionEnabled:NO];
    [_tapBody addSubview:_artwork];

    _titleLabel = YTLabel(YTFontMedium(14), [YTTheme primaryText], 1);
    [_tapBody addSubview:_titleLabel];

    _artistLabel = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 1);
    [_tapBody addSubview:_artistLabel];

    _prevBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_prevBtn setHighlights:YES];
    _prevIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_prevIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_prevIcon setUserInteractionEnabled:NO];
    [_prevBtn addSubview:_prevIcon];
    [self addSubview:_prevBtn];

    _nextBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_nextBtn setHighlights:YES];
    _nextIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_nextIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_nextIcon setUserInteractionEnabled:NO];
    [_nextBtn addSubview:_nextIcon];
    [self addSubview:_nextBtn];

    _playBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_playBtn setHighlights:YES];
    _playIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_playIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_playIcon setUserInteractionEnabled:NO];
    [_playBtn addSubview:_playIcon];

    _spinner = [[YTLoadingRing alloc] initWithFrame:CGRectZero];
    [_spinner setHidden:YES];
    [_playBtn addSubview:_spinner];
    [self addSubview:_playBtn];

    _progressTrack = [[UIView alloc] initWithFrame:CGRectZero];
    [_progressTrack setBackgroundColor:YTColor(0x28FFFFFF)];
    [self addSubview:_progressTrack];

    _progressFill = [[UIView alloc] initWithFrame:CGRectZero];
    [_progressFill setBackgroundColor:[UIColor whiteColor]];
    [self addSubview:_progressFill];

    __weak YTMMiniPlayerBar *weakSelf = self;
    [_tapBody setOnTap:^{
        if (weakSelf.onExpand != nil) {
            weakSelf.onExpand();
        }
    }];

    [_playBtn setOnTap:^{
        [[YTMAudioEngine shared] togglePlayPause];
    }];

    [_prevBtn setOnTap:^{
        [[YTMAudioEngine shared] playPrevious];
    }];

    [_nextBtn setOnTap:^{
        [[YTMAudioEngine shared] playNext];
    }];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(refresh)
                                                 name:YTMAudioStateChangedNotification
                                               object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(updateProgress)
                                                 name:YTMAudioProgressNotification
                                               object:nil];

    [self applyTheme];
    [self refresh];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)applyTheme {
    [self setBackgroundColor:[YTTheme surface]];
    [_divider setBackgroundColor:[YTTheme divider]];
    [_titleLabel setTextColor:[YTTheme primaryText]];
    [_artistLabel setTextColor:[YTTheme secondaryText]];
    [_prevIcon setImage:YTTintedImage(YTImage(@"ytm_prev_sm"), [YTTheme primaryText])];
    [_nextIcon setImage:YTTintedImage(YTImage(@"ytm_next_sm"), [YTTheme primaryText])];
    [self refresh];
}

- (void)refresh {
    YTMAudioEngine *eng = [YTMAudioEngine shared];
    YTMItem *item = [eng currentItem];
    if (item == nil) {
        return;
    }

    [_titleLabel setText:(item.title ?: @"")];
    NSString *artist = [item.artistName length] > 0 ? item.artistName : [item displaySubtitle];
    [_artistLabel setText:(artist ?: @"")];

    if (![_lastArtworkUrl isEqualToString:item.thumbnail]) {
        _lastArtworkUrl = [item.thumbnail copy];
        [YTImageLoader loadInto:_artwork url:item.thumbnail targetWidth:88];
    }

    if (eng.isLoading) {
        [_playIcon setHidden:YES];
        [_spinner setHidden:NO];
        [_spinner start];
    } else {
        [_spinner stop];
        [_spinner setHidden:YES];
        [_playIcon setHidden:NO];
        NSString *iconName = eng.isPlaying ? @"ytm_pause_sm" : @"ytm_play_sm";
        [_playIcon setImage:YTTintedImage(YTImage(iconName), [YTTheme primaryText])];
    }

    [self updateProgress];
}

- (void)updateProgress {
    YTMAudioEngine *eng = [YTMAudioEngine shared];
    CGRect box = [self bounds];
    CGFloat ratio = 0;
    if (eng.duration > 0 && eng.currentTime > 0) {
        ratio = (CGFloat)MIN(1.0, MAX(0.0, eng.currentTime / eng.duration));
    }
    [_progressFill setFrame:CGRectMake(0, box.size.height - 2, floor(box.size.width * ratio), 2)];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];

    [_divider setFrame:CGRectMake(0, 0, box.size.width, 0.5)];

    CGFloat btnW = 36;
    CGFloat rightEdge = box.size.width - 6;
    [_nextBtn setFrame:CGRectMake(rightEdge - btnW, 2, btnW, box.size.height - 4)];
    [_nextIcon setFrame:CGRectMake((btnW - 22) / 2.0, (box.size.height - 4 - 22) / 2.0, 22, 22)];

    [_playBtn setFrame:CGRectMake(rightEdge - btnW * 2, 2, btnW, box.size.height - 4)];
    [_playIcon setFrame:CGRectMake((btnW - 24) / 2.0, (box.size.height - 4 - 24) / 2.0, 24, 24)];
    [_spinner setFrame:CGRectMake((btnW - 22) / 2.0, (box.size.height - 4 - 22) / 2.0, 22, 22)];

    [_prevBtn setFrame:CGRectMake(rightEdge - btnW * 3, 2, btnW, box.size.height - 4)];
    [_prevIcon setFrame:CGRectMake((btnW - 22) / 2.0, (box.size.height - 4 - 22) / 2.0, 22, 22)];

    CGFloat bodyW = CGRectGetMinX([_prevBtn frame]) - 4;
    [_tapBody setFrame:CGRectMake(0, 1, bodyW, box.size.height - 3)];

    CGFloat artSide = 44;
    CGFloat artY = floor((box.size.height - 2 - artSide) / 2.0);
    [_artwork setFrame:CGRectMake(12, artY, artSide, artSide)];

    CGFloat tx = 12 + artSide + 12;
    CGFloat tw = MAX(40, bodyW - tx - 6);
    CGFloat ty = floor((box.size.height - 2 - 36) / 2.0);
    [_titleLabel setFrame:CGRectMake(tx, ty, tw, 19)];
    [_artistLabel setFrame:CGRectMake(tx, ty + 20, tw, 16)];

    [_progressTrack setFrame:CGRectMake(0, box.size.height - 2, box.size.width, 2)];
    [self updateProgress];
}

@end
