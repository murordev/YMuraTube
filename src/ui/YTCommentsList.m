#import "YTSimpleScreens.h"
#import "YTStrings.h"
#import <QuartzCore/QuartzCore.h>
#import "YTApi.h"
#import "YTAuth.h"
#import "YTWebAuth.h"
#import "YTImageLoader.h"
#import "YTMetrics.h"
#import "YTRoundedImageView.h"
#import "YTSettingsSheet.h"
#import "YTTheme.h"
#import "YTUtil.h"
static const CGFloat YTSheetHeight = 400;
static const CGFloat YTSheetSide = 10;
static const CGFloat YTSheetBottom = 6;
static const CGFloat YTSheetRadius = 15;
static const CGFloat YTSheetGrip = 40;
static const CGFloat YTComposerAvatar = 32;
static const CGFloat YTComposerRow = 36;
static const CGFloat YTComposerPad = 8;
static const CGFloat YTComposerHeight = YTComposerRow + YTComposerPad * 2;
static const CGFloat YTComposerGap = 10;
static const CGFloat YTComposerSend = 32;
static const CGFloat YTComposerInset = 14;
#pragma mark - Строка комментария
@interface YTCommentCell : UITableViewCell
+ (CGFloat)heightFor:(NSDictionary *)comment width:(CGFloat)width;
- (void)bind:(NSDictionary *)comment;
@end
@implementation YTCommentCell {
    YTRoundedImageView *_avatar;
    UILabel *_author;
    UILabel *_time;
    UILabel *_text;
    BOOL _reply;
    BOOL _repliesRow;
    BOOL _chat;
}
static const CGFloat YTReplyIndent = 30;
static NSString *const YTRepliesRowKey = @"repliesRow";
static NSString *const YTReplyKey = @"isReply";
static NSString *const YTMoreRepliesKey = @"moreReplies";
static NSString *const YTChatKey = @"isChat";
+ (id)chatLine:(NSDictionary *)item font:(UIFont *)font {
    NSString *author = [item objectForKey:@"author"] ?: @"";
    NSString *text = [item objectForKey:@"text"] ?: @"";
    NSString *whole = [NSString stringWithFormat:@"%@  %@", author, text];
    if (![UILabel instancesRespondToSelector:@selector(setAttributedText:)]) {
        return whole;
    }
    NSMutableAttributedString *line =
        [[NSMutableAttributedString alloc] initWithString:whole];
    [line addAttribute:NSFontAttributeName value:font
                 range:NSMakeRange(0, [whole length])];
    [line addAttribute:NSForegroundColorAttributeName value:[YTTheme primaryText]
                 range:NSMakeRange(0, [whole length])];
    [line addAttribute:NSForegroundColorAttributeName value:[YTTheme secondaryText]
                 range:NSMakeRange(0, [author length])];
    return line;
}
+ (NSString *)chatPlainLine:(NSDictionary *)item {
    return [NSString stringWithFormat:@"%@  %@",
        ([item objectForKey:@"author"] ?: @""),
        ([item objectForKey:@"text"] ?: @"")];
}
+ (CGFloat)textWidthFor:(CGFloat)width {
    return width - 32 - 36 - 10;
}
+ (CGFloat)textWidthFor:(CGFloat)width reply:(BOOL)reply {
    return [self textWidthFor:width] - (reply ? YTReplyIndent : 0);
}
+ (CGFloat)heightFor:(NSDictionary *)comment width:(CGFloat)width {
    if ([comment objectForKey:YTChatKey] != nil) {
        CGFloat room = width - 32 - 24 - 8;
        CGFloat textHeight = YTTextHeight([self chatPlainLine:comment],
                                          YTFontRegular(14), room, 8);
        return MAX(24, textHeight) + 12;
    }
    if ([comment objectForKey:YTRepliesRowKey] != nil) {
        return ceil([YTFontSemiBold(13) lineHeight]) + 16;
    }
    CGFloat authorHeight = ceil([YTFontBold(15) lineHeight]);
    BOOL reply = ([comment objectForKey:YTReplyKey] != nil);
    CGFloat textHeight = YTTextHeight([comment objectForKey:@"text"],
                                      YTFontRegular(14),
                                      [self textWidthFor:width reply:reply], 12);
    CGFloat block = MAX(36, authorHeight + 4 + textHeight);
    return 10 + block + 10;
}
- (id)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (self == nil) {
        return nil;
    }
    [self setSelectionStyle:UITableViewCellSelectionStyleNone];
    [self setBackgroundColor:[UIColor clearColor]];
    [[self contentView] setBackgroundColor:[UIColor clearColor]];
    [self setClipsToBounds:NO];
    [[self contentView] setClipsToBounds:NO];
    _avatar = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_avatar setCircular:YES];
    [[self contentView] addSubview:_avatar];
    _author = YTLabel(YTFontBold(15), [YTTheme secondaryText], 1);
    [[self contentView] addSubview:_author];
    _time = YTLabel(YTFontRegular(12), [YTTheme mutedText], 1);
    [_time setTextAlignment:NSTextAlignmentRight];
    [[self contentView] addSubview:_time];
    _text = YTLabel(YTFontRegular(14), [YTTheme primaryText], 12);
    [[self contentView] addSubview:_text];
    return self;
}
- (void)bind:(NSDictionary *)comment {
    [_avatar setPlaceholderColor:[YTTheme avatarPlaceholder]];
    [_author setTextColor:[YTTheme secondaryText]];
    [_time setTextColor:[YTTheme mutedText]];
    [_text setTextColor:[YTTheme primaryText]];
    _reply = ([comment objectForKey:YTReplyKey] != nil);
    _repliesRow = ([comment objectForKey:YTRepliesRowKey] != nil);
    _chat = ([comment objectForKey:YTChatKey] != nil);
    if (_chat) {
        [_avatar setHidden:NO];
        [_author setHidden:YES];
        [_time setHidden:YES];
        [_text setHidden:NO];
        [_text setFont:YTFontRegular(14)];
        [_text setNumberOfLines:8];
        id line = [[self class] chatLine:comment font:YTFontRegular(14)];
        if ([line isKindOfClass:[NSString class]]) {
            [_text setText:line];
        } else {
            [_text setAttributedText:line];
        }
        NSString *avatar = [comment objectForKey:@"avatar"];
        [_avatar setImage:nil];
        if ([avatar length] > 0) {
            [YTImageLoader loadInto:_avatar url:avatar targetWidth:24];
        }
        [self setNeedsLayout];
        return;
    }
    if (_repliesRow) {
        [_avatar setHidden:YES];
        [_time setHidden:YES];
        [_text setHidden:YES];
        [_author setHidden:NO];
        [_author setFont:YTFontSemiBold(13)];
        [_author setTextColor:[YTTheme accentBlue]];
        [_author setText:[comment objectForKey:@"title"]];
        [self setNeedsLayout];
        return;
    }
    [_avatar setHidden:NO];
    [_time setHidden:NO];
    [_text setHidden:NO];
    [_author setFont:YTFontBold(15)];
    [_author setText:[comment objectForKey:@"author"]];
    [_time setText:[comment objectForKey:@"published"]];
    [_text setText:[comment objectForKey:@"text"]];
    [YTImageLoader loadInto:_avatar
                        url:[comment objectForKey:@"avatar"]
                targetWidth:36];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = [[self contentView] bounds].size.width;
    if (width <= 0) {
        return;
    }
    CGFloat authorHeight = ceil([[_author font] lineHeight]);
    if (_chat) {
        CGFloat room = width - 32 - 24 - 8;
        [_avatar setFrame:CGRectMake(16, 6, 24, 24)];
        [_text setFrame:CGRectMake(16 + 24 + 8, 6, room,
                                   [self bounds].size.height - 12)];
        return;
    }
    if (_repliesRow) {
        [_author setFrame:CGRectMake(YTReplyIndent, 8,
                                     width - YTReplyIndent, authorHeight)];
        return;
    }
    CGFloat indent = _reply ? YTReplyIndent : 0;
    CGFloat textWidth = [[self class] textWidthFor:width + 32 reply:_reply];
    CGFloat left = indent + 36 + 10;
    CGFloat timeWidth = 90;
    [_avatar setFrame:CGRectMake(indent, 10, 36, 36)];
    [_author setFrame:CGRectMake(left, 10, textWidth - timeWidth - 8, authorHeight)];
    [_time setFrame:CGRectMake(left + textWidth - timeWidth, 10, timeWidth, authorHeight)];
    CGFloat textHeight = YTTextHeight([_text text], [_text font], textWidth, 12);
    [_text setFrame:CGRectMake(left, 10 + authorHeight + 4, textWidth, textHeight)];
}
@end
#pragma mark - Панель
@interface YTCommentsSheet () <UITableViewDataSource, UITableViewDelegate,
                               UIGestureRecognizerDelegate, UITextFieldDelegate>
@end
@implementation YTCommentsSheet {
    UIView *_panel;
    UIView *_grip;
    YTTappableView *_gripArea;
    UITableView *_table;
    YTStatusView *_status;
    UIView *_composer;
    UIView *_composerLine;
    YTRoundedImageView *_composerAvatar;
    UIView *_pill;
    YTTextField *_input;
    UIButton *_send;
    BOOL _avatarAsked;
    NSString *_videoId;
    NSString *_createParams;
    BOOL _sending;
    BOOL _warnedAboutLogin;
    CGFloat _keyboardLift;
    NSString *_token;
    NSMutableArray *_items;
    NSString *_chatToken;
    NSTimer *_chatTimer;
    UILabel *_heading;
    UILabel *_viewers;
    UIButton *_filterButton;
    UIButton *_closeButton;
    UIView *_banner;
    UILabel *_bannerText;
    NSArray *_chatFilters;
    NSUInteger _chatFilter;
    YTPager *_pager;
    YTGeneration *_generation;
    NSMutableArray *_heights;
    CGFloat _measuredWidth;
    BOOL _loadingReplies;
    CGRect _place;
    BOOL _dragging;
    UITapGestureRecognizer *_tap;
    NSInteger _mode;
    NSString *_modeParams;
    NSDictionary *_modeItem;
    UIView *_modeBar;
    UILabel *_modeLabel;
    UIButton *_modeCancel;
    YTSettingsSheet *_actions;
    BOOL _open;
}
enum {
    YTComposeNew = 0,
    YTComposeReply = 1,
    YTComposeEdit = 2
};
static const CGFloat YTComposerModeBar = 26;
- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }
    _items = [NSMutableArray array];
    _heights = [NSMutableArray array];
    _pager = [[YTPager alloc] init];
    _generation = [[YTGeneration alloc] init];
    [self setHidden:YES];
    [self setBackgroundColor:[UIColor clearColor]];
    _panel = [[UIView alloc] initWithFrame:CGRectZero];
    [_panel setBackgroundColor:[YTTheme divider]];
    [[_panel layer] setCornerRadius:YTSheetRadius];
    [_panel setClipsToBounds:YES];
    [self addSubview:_panel];
    __weak YTCommentsSheet *weakSelf = self;
    _heading = YTLabel(YTFontBold(17), [YTTheme primaryText], 1);
    [_heading setHidden:YES];
    [_panel addSubview:_heading];
    _viewers = YTLabel(YTFontRegular(13), [YTTheme mutedText], 1);
    [_viewers setHidden:YES];
    [_panel addSubview:_viewers];
    _filterButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [[_filterButton titleLabel] setFont:YTFontRegular(13)];
    [_filterButton setTitleColor:[YTTheme secondaryText] forState:UIControlStateNormal];
    [[_filterButton titleLabel] setTextAlignment:NSTextAlignmentLeft];
    [_filterButton setContentHorizontalAlignment:UIControlContentHorizontalAlignmentLeft];
    [_filterButton addTarget:self
                      action:@selector(switchChatFilter)
            forControlEvents:UIControlEventTouchUpInside];
    [_filterButton setHidden:YES];
    [_panel addSubview:_filterButton];
    _closeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [[_closeButton titleLabel] setFont:YTFontRegular(22)];
    [_closeButton setTitle:@"✕" forState:UIControlStateNormal];
    [_closeButton setTitleColor:[YTTheme primaryText] forState:UIControlStateNormal];
    [_closeButton addTarget:self
                     action:@selector(close)
           forControlEvents:UIControlEventTouchUpInside];
    [_closeButton setHidden:YES];
    [_panel addSubview:_closeButton];
    _banner = [[YTPillView alloc] initWithFrame:CGRectZero];
    [(YTPillView *)_banner setCornerRadius:10];
    [(YTPillView *)_banner setFillColor:[YTTheme surfaceAlt]];
    [_banner setHidden:YES];
    [_panel addSubview:_banner];
    _bannerText = YTLabel(YTFontRegular(13), [YTTheme primaryText], 2);
    [_banner addSubview:_bannerText];
    _gripArea = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_gripArea setHighlights:NO];
    [_gripArea setOnTap:^{ [weakSelf close]; }];
    [_panel addSubview:_gripArea];
    _grip = [[UIView alloc] initWithFrame:CGRectZero];
    [_grip setBackgroundColor:[UIColor grayColor]];
    [[_grip layer] setCornerRadius:2];
    [_grip setUserInteractionEnabled:NO];
    [_gripArea addSubview:_grip];
    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    [_table setDataSource:self];
    [_table setDelegate:self];
    [_table setSeparatorStyle:UITableViewCellSeparatorStyleNone];
    [_table setBackgroundColor:[UIColor clearColor]];
    [_table setBackgroundView:nil];
    [_panel addSubview:_table];
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc]
        initWithTarget:self action:@selector(commentHeld:)];
    [_table addGestureRecognizer:hold];
    _status = [[YTStatusView alloc] initWithFrame:CGRectZero];
    [_panel addSubview:_status];
    [self buildComposer];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardShown:)
                                                 name:UIKeyboardWillShowNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardHidden:)
                                                 name:UIKeyboardWillHideNotification
                                               object:nil];
    _tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)];
    [_tap setDelegate:self];
    [self addGestureRecognizer:_tap];
    UIPanGestureRecognizer *swipe =
        [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    [swipe setDelegate:self];
    [_panel addGestureRecognizer:swipe];
    return self;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
#pragma mark - Поле ввода
- (void)buildComposer {
    _composer = [[UIView alloc] initWithFrame:CGRectZero];
    [_composer setHidden:YES];
    [_panel addSubview:_composer];
    _composerLine = [[UIView alloc] initWithFrame:CGRectZero];
    [_composer addSubview:_composerLine];
    _composerAvatar = [[YTRoundedImageView alloc] initWithFrame:CGRectZero];
    [_composerAvatar setCircular:YES];
    [_composer addSubview:_composerAvatar];
    _pill = [[UIView alloc] initWithFrame:CGRectZero];
    [[_pill layer] setCornerRadius:YTComposerRow / 2];
    [_pill setClipsToBounds:YES];
    [_composer addSubview:_pill];
    _modeBar = [[UIView alloc] initWithFrame:CGRectZero];
    [_modeBar setHidden:YES];
    [_composer addSubview:_modeBar];
    _modeLabel = YTLabel(YTFontRegular(12), [YTTheme secondaryText], 1);
    [_modeBar addSubview:_modeLabel];
    _modeCancel = [UIButton buttonWithType:UIButtonTypeCustom];
    [_modeCancel setTitle:@"✕" forState:UIControlStateNormal];
    [[_modeCancel titleLabel] setFont:YTFontRegular(14)];
    [_modeCancel addTarget:self
                    action:@selector(cancelMode)
          forControlEvents:UIControlEventTouchUpInside];
    [_modeBar addSubview:_modeCancel];
    _input = [[YTTextField alloc] initWithFrame:CGRectZero];
    [_input setDelegate:self];
    [_input setFont:YTFontRegular(14)];
    [_input setBorderStyle:UITextBorderStyleNone];
    [_input setReturnKeyType:UIReturnKeySend];
    [_input setAutocorrectionType:UITextAutocorrectionTypeYes];
    [_input setBackgroundColor:[UIColor clearColor]];
    [_pill addSubview:_input];
    _send = [UIButton buttonWithType:UIButtonTypeCustom];
    [_send setImage:YTIcon(@"pl_send") forState:UIControlStateNormal];
    [_send addTarget:self
              action:@selector(sendComment)
    forControlEvents:UIControlEventTouchUpInside];
    [_composer addSubview:_send];
    [_input addTarget:self
               action:@selector(inputChanged)
     forControlEvents:UIControlEventEditingChanged];
    [self applyComposerTheme];
    [self updateSendState];
}
- (void)applyComposerTheme {
    [_composerLine setBackgroundColor:[YTTheme surfaceAlt]];
    [_composerAvatar setPlaceholderColor:[YTTheme avatarPlaceholder]];
    [_pill setBackgroundColor:[YTTheme surface]];
    [_input setTextColor:[YTTheme primaryText]];
    [_input setPlaceholder:YTLoc(@"Добавьте комментарий")];
    [_input setPlaceholderColor:[YTTheme secondaryText]];
    [_send setImage:YTIcon(@"pl_send") forState:UIControlStateNormal];
}
- (void)inputChanged {
    [self updateSendState];
}
- (void)updateSendState {
    BOOL ready = !_sending && [[_input text] length] > 0;
    if ([_send isHidden] == !ready) {
        return;
    }
    [_send setHidden:!ready];
    [self layoutComposer];
}
- (CGFloat)composerHeight {
    return YTComposerHeight + (_mode == YTComposeNew ? 0 : YTComposerModeBar);
}
- (void)layoutComposer {
    CGFloat width = [_composer bounds].size.width;
    [_composerLine setFrame:CGRectMake(0, 0, width, 0.5)];
    CGFloat top = YTComposerPad;
    if (_mode != YTComposeNew) {
        [_modeBar setFrame:CGRectMake(0, 2, width, YTComposerModeBar)];
        [_modeLabel setFrame:CGRectMake(0, 0, width - YTComposerSend,
                                        YTComposerModeBar)];
        [_modeCancel setFrame:CGRectMake(width - YTComposerSend, 0,
                                         YTComposerSend, YTComposerModeBar)];
        top += YTComposerModeBar;
    }
    [_composerAvatar setFrame:CGRectMake(0, top + (YTComposerRow - YTComposerAvatar) / 2,
                                         YTComposerAvatar, YTComposerAvatar)];
    CGFloat left = YTComposerAvatar + YTComposerGap;
    CGFloat taken = [_send isHidden] ? 0 : YTComposerSend + YTComposerGap;
    [_pill setFrame:CGRectMake(left, top, width - left - taken, YTComposerRow)];
    [_input setFrame:CGRectMake(YTComposerInset, 0,
                                [_pill bounds].size.width - YTComposerInset * 2,
                                YTComposerRow)];
    [_send setFrame:CGRectMake(width - YTComposerSend,
                               top + (YTComposerRow - YTComposerSend) / 2,
                               YTComposerSend, YTComposerSend)];
}
- (void)loadComposerAvatar {
    if (_avatarAsked) {
        return;
    }
    _avatarAsked = YES;
    YTAsync(^{
        NSDictionary *profile = [YTApi accountProfile];
        NSString *avatar = [profile objectForKey:@"avatar"];
        if ([avatar length] == 0) {
            return;
        }
        YTMain(^{
            [YTImageLoader loadInto:_composerAvatar
                                url:avatar
                        targetWidth:YTComposerAvatar];
        });
    });
}
- (void)updateComposer {
    BOOL signedIn = [YTAuth isSignedIn] || [YTWebAuth isSignedIn];
    BOOL allowed = signedIn && [_videoId length] > 0;
    [_composer setHidden:!allowed];
    if (allowed) {
        [self loadComposerAvatar];
    } else {
        [_input resignFirstResponder];
    }
    NSLog(@"[YouTube/Комментарий] Поле ввода: %@ (вход: токен %@, сессия %@, "
          @"метка %@, ролик %@)",
          allowed ? @"показано" : @"скрыто",
          [YTAuth isSignedIn] ? @"есть" : @"нет",
          [YTWebAuth isSignedIn] ? @"есть" : @"нет",
          [_createParams length] > 0 ? @"пришла со списком" : @"спросим при отправке",
          [_videoId length] > 0 ? _videoId : @"не передан");
    [self setNeedsLayout];
}
- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [self sendComment];
    return NO;
}
#pragma mark - Ответ и правка
- (void)commentHeld:(UILongPressGestureRecognizer *)gesture {
    if ([gesture state] != UIGestureRecognizerStateBegan) {
        return;
    }
    NSIndexPath *path = [_table indexPathForRowAtPoint:[gesture locationInView:_table]];
    if (path == nil || (NSUInteger)[path row] >= [_items count]) {
        return;
    }
    NSDictionary *item = [_items objectAtIndex:(NSUInteger)[path row]];
    if ([item objectForKey:YTRepliesRowKey] != nil) {
        return;
    }
    NSString *reply = [item objectForKey:@"replyParams"];
    NSString *edit = [item objectForKey:@"editParams"];
    NSMutableArray *rows = [NSMutableArray array];
    __weak YTCommentsSheet *weakSelf = self;
    if ([reply length] > 0) {
        [rows addObject:[YTSheetRow command:@"pl_send"
                                      title:YTLoc(@"Ответить")
                                     action:^{
            [weakSelf beginMode:YTComposeReply item:item params:reply];
        }]];
    }
    if ([edit length] > 0) {
        [rows addObject:[YTSheetRow command:@"pl_settings"
                                      title:YTLoc(@"Изменить")
                                     action:^{
            [weakSelf beginMode:YTComposeEdit item:item params:edit];
        }]];
    }
    if ([rows count] == 0) {
        return;
    }
    if (_actions == nil) {
        _actions = [[YTSettingsSheet alloc] initWithDark:NO];
    }
    [_actions setTitle:YTLoc(@"Комментарий") rows:rows];
    [_actions openIn:self];
}
- (void)beginMode:(NSInteger)mode
             item:(NSDictionary *)item
           params:(NSString *)params {
    [_actions close];
    _mode = mode;
    _modeParams = [params copy];
    _modeItem = item;
    if (mode == YTComposeEdit) {
        [_modeLabel setText:YTLoc(@"Правка своего комментария")];
        [_input setText:[item objectForKey:@"text"]];
    } else {
        NSString *author = [item objectForKey:@"author"];
        [_modeLabel setText:YTLocF(@"Ответ %@",
            [author length] > 0 ? author : YTLoc(@"на комментарий"))];
        [_input setText:@""];
    }
    [_modeBar setHidden:NO];
    [self applyComposerTheme];
    [self updateSendState];
    [self setNeedsLayout];
    [_input becomeFirstResponder];
}
- (void)cancelMode {
    if (_mode == YTComposeNew) {
        return;
    }
    _mode = YTComposeNew;
    _modeParams = nil;
    _modeItem = nil;
    [_modeBar setHidden:YES];
    [_input setText:@""];
    [self updateSendState];
    [self setNeedsLayout];
}
- (void)sendComment {
    NSString *text = [_input text];
    if (_sending || [text length] == 0) {
        return;
    }
    if (_mode != YTComposeNew) {
        [self sendMode:text];
        return;
    }
    if ([_createParams length] == 0 && ![YTWebAuth isSignedIn]) {
        [self showBrowserLoginNeeded:nil];
        return;
    }
    _sending = YES;
    [self updateSendState];
    [_input resignFirstResponder];
    NSString *video = [_videoId copy];
    NSString *params = [_createParams copy];
    NSString *token = [_token copy];
    NSInteger generation = [_generation current];
    YTAsync(^{
        NSString *reason = nil;
        BOOL sent = [YTApi postComment:text video:video params:params
                                 token:token reason:&reason];
        YTMain(^{
            _sending = NO;
            [self updateSendState];
            if (![_generation isCurrent:generation]) {
                return;
            }
            if (!sent) {
                [self showSendFailure:reason];
                return;
            }
            [_input setText:@""];
            [self updateSendState];
            [self insertOwnComment:text];
        });
    });
}
- (void)sendMode:(NSString *)text {
    NSInteger mode = _mode;
    NSString *params = [_modeParams copy];
    NSDictionary *item = _modeItem;
    _sending = YES;
    [self updateSendState];
    [_input resignFirstResponder];
    NSInteger generation = [_generation current];
    YTAsync(^{
        NSString *reason = nil;
        BOOL sent = (mode == YTComposeEdit)
            ? [YTApi editComment:text params:params reason:&reason]
            : [YTApi replyComment:text params:params reason:&reason];
        YTMain(^{
            _sending = NO;
            [self updateSendState];
            if (![_generation isCurrent:generation]) {
                return;
            }
            if (!sent) {
                [self showSendFailure:reason];
                return;
            }
            if (mode == YTComposeEdit) {
                [self replaceText:text in:item];
            }
            [self cancelMode];
        });
    });
}
- (void)replaceText:(NSString *)text in:(NSDictionary *)item {
    NSUInteger at = [_items indexOfObjectIdenticalTo:item];
    if (at == NSNotFound) {
        return;
    }
    NSMutableDictionary *fixed = [NSMutableDictionary dictionaryWithDictionary:item];
    [fixed setObject:text forKey:@"text"];
    [_items replaceObjectAtIndex:at withObject:fixed];
    [_heights removeAllObjects];
    [self measureFrom:0];
    [_table reloadData];
}
- (void)insertOwnComment:(NSString *)text {
    NSDictionary *profile = [YTApi accountProfile];
    NSMutableDictionary *own = [NSMutableDictionary dictionary];
    [own setObject:text forKey:@"text"];
    [own setObject:YTLoc(@"только что") forKey:@"published"];
    NSString *name = [profile objectForKey:@"name"];
    NSString *avatar = [profile objectForKey:@"avatar"];
    [own setObject:([name length] > 0 ? name : YTLoc(@"Вы")) forKey:@"author"];
    if ([avatar length] > 0) { [own setObject:avatar forKey:@"avatar"]; }
    [_items insertObject:own atIndex:0];
    CGFloat width = _measuredWidth > 0 ? _measuredWidth : [_table bounds].size.width;
    [_heights insertObject:[NSNumber numberWithDouble:
        [YTCommentCell heightFor:own width:width]] atIndex:0];
    [_status hide];
    [_table reloadData];
    [_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]
                  atScrollPosition:UITableViewScrollPositionTop
                          animated:YES];
}
- (void)showSendFailure:(NSString *)reason {
    if (![YTWebAuth isSignedIn]) {
        [self showBrowserLoginNeeded:reason];
        return;
    }
    NSString *message = [reason length] > 0
        ? reason
        : YTLoc(@"YouTube отказал в отправке и причины не назвал. "
                @"Подробности — в журнале приложения.");
    UIAlertView *alert = [[UIAlertView alloc]
        initWithTitle:YTLoc(@"Комментарий не принят")
              message:message
             delegate:nil
    cancelButtonTitle:YTLoc(@"Понятно")
    otherButtonTitles:nil];
    [alert show];
}
- (void)showBrowserLoginNeeded:(NSString *)said {
    NSMutableString *message = [NSMutableString stringWithString:
        YTLoc(@"Чтобы писать комментарии, войдите в аккаунт в настройках "
              @"приложения — «Вход в браузере». Входа по коду для этого мало: "
              @"разрешение на запись YouTube выдаёт только сессии браузера.")];
    if ([said length] > 0) {
        [message appendFormat:@"\n\n%@", said];
    }
    UIAlertView *alert = [[UIAlertView alloc]
        initWithTitle:YTLoc(@"Нужен вход в браузере")
              message:message
             delegate:nil
    cancelButtonTitle:YTLoc(@"Понятно")
    otherButtonTitles:nil];
    [alert show];
}
- (BOOL)textFieldShouldBeginEditing:(UITextField *)field {
    if (_warnedAboutLogin || [YTWebAuth isSignedIn] || [_createParams length] > 0) {
        return YES;
    }
    _warnedAboutLogin = YES;
    [self showBrowserLoginNeeded:nil];
    return YES;
}
#pragma mark - Клавиатура
- (void)keyboardShown:(NSNotification *)note {
    if (!_open || [_composer isHidden]) {
        return;
    }
    NSValue *box = [[note userInfo] objectForKey:UIKeyboardFrameEndUserInfoKey];
    if (box == nil) {
        return;
    }
    CGRect keyboard = [self convertRect:[box CGRectValue] fromView:nil];
    CGFloat lift = [self bounds].size.height - keyboard.origin.y;
    if (lift < 0) { lift = 0; }
    if (lift == _keyboardLift) {
        return;
    }
    _keyboardLift = lift;
    [self setNeedsLayout];
    [UIView animateWithDuration:0.25 animations:^{
        [self layoutIfNeeded];
    }];
}
- (void)keyboardHidden:(NSNotification *)note {
    if (_keyboardLift == 0) {
        return;
    }
    _keyboardLift = 0;
    [self setNeedsLayout];
    [UIView animateWithDuration:0.2 animations:^{
        [self layoutIfNeeded];
    }];
}
- (void)layoutPanel {
    [_panel setFrame:_place];
}
#pragma mark -
- (BOOL)isOpen {
    return _open;
}
- (void)openWithLiveChat:(NSString *)token
                   items:(NSArray *)seen
                   video:(NSString *)videoId
                 viewers:(NSString *)viewers
                 filters:(NSArray *)filters {
    if (_open) {
        return;
    }
    _open = YES;
    _videoId = [videoId copy];
    _chatToken = [token copy];
    _createParams = nil;
    _warnedAboutLogin = NO;
    [_composer setHidden:YES];
    [_input resignFirstResponder];
    [_heading setText:YTLoc(@"Чат")];
    [_heading setHidden:NO];
    [_viewers setText:([viewers length] > 0
        ? [NSString stringWithFormat:@"· %@", viewers] : @"")];
    [_viewers setHidden:([viewers length] == 0)];
    [_closeButton setHidden:NO];
    _chatFilters = filters;
    _chatFilter = ([filters count] > 1) ? 1 : 0;
    if ([_chatFilters count] > 1) {
        NSString *own = [[_chatFilters objectAtIndex:_chatFilter] objectForKey:@"token"];
        if ([own length] > 0) {
            _chatToken = [own copy];
        }
    }
    [self showChatFilterTitle];
    [_banner setHidden:YES];
    _token = nil;
    [_generation next];
    [_items removeAllObjects];
    [_heights removeAllObjects];
    [_pager reset];
    if ([seen count] > 0) {
        [_items addObjectsFromArray:seen];
    }
    [self setHidden:NO];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    CGRect shown = [_panel frame];
    CGRect hidden = shown;
    hidden.origin.y += YTSheetHeight + 10;
    [_panel setFrame:hidden];
    [UIView animateWithDuration:0.25 animations:^{
        [_panel setFrame:shown];
    }];
    [_table reloadData];
    if ([_items count] > 0) {
        [_status hide];
        [self scrollChatToEnd];
    } else {
        [_status showBusy];
    }
    [self pollChat];
}
- (void)pollChat {
    NSString *token = [_chatToken copy];
    if (!_open || [token length] == 0) {
        return;
    }
    __weak YTCommentsSheet *weakSelf = self;
    YTAsync(^{
        NSDictionary *page = [YTApi liveChat:token];
        YTMain(^{
            YTCommentsSheet *sheet = weakSelf;
            if (sheet == nil) {
                return;
            }
            [sheet applyChat:page after:token];
        });
    });
}
- (void)applyChat:(NSDictionary *)page after:(NSString *)asked {
    if (!_open || ![asked isEqualToString:_chatToken]) {
        return;
    }
    NSTimeInterval wait = 10.0;
    if (page != nil) {
        NSString *next = [page objectForKey:@"token"];
        if ([next length] > 0) {
            _chatToken = [next copy];
        }
        NSNumber *said = [page objectForKey:@"wait"];
        if (said != nil) {
            wait = [said doubleValue];
        }
        NSDictionary *pinned = [page objectForKey:@"banner"];
        if (pinned != nil) {
            NSString *who = [pinned objectForKey:@"author"];
            NSString *what = [pinned objectForKey:@"text"];
            [_bannerText setText:([who length] > 0
                ? [NSString stringWithFormat:@"%@: %@", who, what]
                : what)];
            [_banner setHidden:NO];
            [self setNeedsLayout];
        }
        NSArray *fresh = [page objectForKey:@"items"];
        if ([fresh count] > 0) {
            BOOL atEnd = [self chatIsAtEnd];
            [_items addObjectsFromArray:fresh];
            while ([_items count] > 300) {
                [_items removeObjectAtIndex:0];
            }
            [_status hide];
            [_table reloadData];
            if (atEnd) {
                [self scrollChatToEnd];
            }
        }
    }
    if ([_items count] == 0) {
        [_status showMessage:YTLoc(@"В чате пока тихо")];
    }
    [_chatTimer invalidate];
    _chatTimer = [NSTimer scheduledTimerWithTimeInterval:MAX(2.0, wait)
                                                  target:self
                                                selector:@selector(pollChat)
                                                userInfo:nil
                                                 repeats:NO];
}
- (void)showChatFilterTitle {
    if ([_chatFilters count] < 2) {
        [_filterButton setHidden:YES];
        return;
    }
    NSString *title = (_chatFilter == 0)
        ? YTLoc(@"Интересные сообщения")
        : YTLoc(@"Все сообщения");
    [_filterButton setTitle:title forState:UIControlStateNormal];
    [_filterButton setHidden:NO];
    [self setNeedsLayout];
}
- (void)switchChatFilter {
    if ([_chatFilters count] < 2) {
        return;
    }
    _chatFilter = (_chatFilter + 1) % [_chatFilters count];
    NSString *token = [[_chatFilters objectAtIndex:_chatFilter] objectForKey:@"token"];
    if ([token length] == 0) {
        return;
    }
    [_chatTimer invalidate];
    _chatTimer = nil;
    _chatToken = [token copy];
    [_items removeAllObjects];
    [_heights removeAllObjects];
    [_table reloadData];
    [_status showBusy];
    [self showChatFilterTitle];
    [self pollChat];
}
- (BOOL)chatIsAtEnd {
    CGFloat bottom = [_table contentOffset].y + [_table bounds].size.height;
    return (bottom >= [_table contentSize].height - 40.0);
}
- (void)scrollChatToEnd {
    NSUInteger count = [_items count];
    if (count == 0) {
        return;
    }
    [_table scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)(count - 1)
                                                      inSection:0]
                  atScrollPosition:UITableViewScrollPositionBottom
                          animated:NO];
}
- (void)openWithToken:(NSString *)token {
    [self openWithToken:token page:nil video:nil];
}
- (void)openWithToken:(NSString *)token page:(NSDictionary *)page {
    [self openWithToken:token page:page video:nil];
}
- (void)openWithToken:(NSString *)token
                 page:(NSDictionary *)page
                video:(NSString *)videoId {
    if (_open) {
        return;
    }
    _open = YES;
    _videoId = [videoId copy];
    [self updateComposer];
    [self setHidden:NO];
    [self setNeedsLayout];
    [self layoutIfNeeded];
    CGRect shown = [_panel frame];
    CGRect hidden = shown;
    hidden.origin.y += YTSheetHeight + 10;
    [_panel setFrame:hidden];
    [UIView animateWithDuration:0.25 animations:^{
        [_panel setFrame:shown];
    }];
    if ([_token isEqualToString:token] && [_items count] > 0) {
        return;
    }
    _token = [token copy];
    _createParams = nil;
    _warnedAboutLogin = NO;
    [self updateComposer];
    [_generation next];
    [_items removeAllObjects];
    [_heights removeAllObjects];
    [_pager reset];
    [_table reloadData];
    if (page != nil) {
        [self applyPage:page];
        return;
    }
    [self loadPage:token];
}
- (void)close {
    if (!_open) {
        return;
    }
    _open = NO;
    [_chatTimer invalidate];
    _chatTimer = nil;
    _chatToken = nil;
    _chatFilters = nil;
    [_heading setHidden:YES];
    [_viewers setHidden:YES];
    [_filterButton setHidden:YES];
    [_closeButton setHidden:YES];
    [_banner setHidden:YES];
    [_input resignFirstResponder];
    _keyboardLift = 0;
    CGRect shown = _place;
    CGRect hidden = shown;
    hidden.origin.y += YTSheetHeight + 10;
    [_panel setFrame:shown];
    [UIView animateWithDuration:0.2
                     animations:^{ [_panel setFrame:hidden]; }
                     completion:^(BOOL finished) {
        if (!_open) {
            [self setHidden:YES];
            [_panel setFrame:shown];
        }
    }];
}
- (void)loadPage:(NSString *)token {
    NSInteger generation = [_generation current];
    if ([_items count] == 0) {
        [_status showBusy];
    }
    YTAsync(^{
        NSDictionary *page = [YTApi comments:token];
        YTMain(^{
            [_pager finish];
            if (![_generation isCurrent:generation]) {
                return;
            }
            [self applyPage:page];
        });
    });
}
- (void)applyPage:(NSDictionary *)page {
    NSArray *items = [page objectForKey:@"items"];
    if ([_createParams length] == 0) {
        NSString *params = [page objectForKey:@"createParams"];
        if ([params length] > 0) {
            _createParams = [params copy];
            [self updateComposer];
        }
    }
    if ([items count] == 0 && [_items count] == 0) {
        NSString *said = [page objectForKey:@"disabledMessage"];
        if ([said length] > 0) {
            _createParams = nil;
            [_composer setHidden:YES];
            [_input resignFirstResponder];
            [self setNeedsLayout];
        }
        [_status showMessage:[said length] > 0 ? said : YTLoc(@"Комментариев нет")];
        return;
    }
    [_status hide];
    NSUInteger first = [_items count];
    for (NSDictionary *comment in items) {
        [_items addObject:comment];
        NSString *token = [comment objectForKey:@"replies"];
        if ([token length] == 0) {
            continue;
        }
        NSString *count = [comment objectForKey:@"replyCount"];
        NSString *title = [count length] > 0
            ? YTLocF(@"Ответы (%@)", count)
            : YTLoc(@"Ответы");
        [_items addObject:[NSDictionary dictionaryWithObjectsAndKeys:
            [NSNumber numberWithBool:YES], YTRepliesRowKey,
            title, @"title",
            token, @"replies",
            nil]];
    }
    [_pager setToken:[page objectForKey:@"continuation"]];
    [self measureFrom:first];
    if (first > 0) {
        NSMutableArray *paths = [NSMutableArray array];
        for (NSUInteger i = first; i < [_items count]; i++) {
            [paths addObject:[NSIndexPath indexPathForRow:i inSection:0]];
        }
        [_table insertRowsAtIndexPaths:paths
                      withRowAnimation:UITableViewRowAnimationNone];
    } else {
        [_table reloadData];
    }
}
- (void)measureFrom:(NSUInteger)first {
    CGFloat width = [_table bounds].size.width;
    if (width <= 0) {
        width = [self bounds].size.width - YTSheetSide * 2 - 32;
    }
    _measuredWidth = width;
    for (NSUInteger i = first; i < [_items count]; i++) {
        CGFloat height = [YTCommentCell heightFor:[_items objectAtIndex:i] width:width];
        [_heights addObject:[NSNumber numberWithDouble:height]];
    }
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[_items count];
}
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)path {
    NSUInteger row = (NSUInteger)[path row];
    if (row < [_heights count]) {
        return [[_heights objectAtIndex:row] doubleValue];
    }
    return 60;
}
- (UITableViewCell *)tableView:(UITableView *)tableView
         cellForRowAtIndexPath:(NSIndexPath *)path {
    static NSString *identifier = @"comment";
    YTCommentCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (cell == nil) {
        cell = [[YTCommentCell alloc] initWithStyle:UITableViewCellStyleDefault
                                    reuseIdentifier:identifier];
    }
    [cell bind:[_items objectAtIndex:[path row]]];
    return cell;
}
- (void)tableView:(UITableView *)tableView
        didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:NO];
    NSUInteger row = (NSUInteger)[path row];
    if (row >= [_items count]) {
        return;
    }
    NSDictionary *item = [_items objectAtIndex:row];
    if ([item objectForKey:YTRepliesRowKey] == nil || _loadingReplies) {
        return;
    }
    NSString *token = [item objectForKey:@"replies"];
    if ([token length] == 0) {
        return;
    }
    [self loadReplies:token after:item more:NO];
}
- (void)loadReplies:(NSString *)token
              after:(NSDictionary *)item
               more:(BOOL)more {
    _loadingReplies = YES;
    NSInteger generation = [_generation current];
    YTAsync(^{
        NSDictionary *page = [YTApi comments:token replies:YES];
        YTMain(^{
            _loadingReplies = NO;
            if (![_generation isCurrent:generation]) {
                return;
            }
            NSUInteger at = [_items indexOfObjectIdenticalTo:item];
            if (at == NSNotFound) {
                return;
            }
            NSArray *replies = [page objectForKey:@"items"];
            NSUInteger put;
            if (more) {
                if ([item isKindOfClass:[NSMutableDictionary class]]) {
                    [(NSMutableDictionary *)item removeObjectForKey:YTMoreRepliesKey];
                }
                put = at + 1;
            } else {
                [_items removeObjectAtIndex:at];
                [_heights removeObjectAtIndex:at];
                put = at;
            }
            NSMutableDictionary *last = nil;
            for (NSDictionary *reply in replies) {
                NSMutableDictionary *marked = [reply mutableCopy];
                [marked setObject:[NSNumber numberWithBool:YES] forKey:YTReplyKey];
                [marked removeObjectForKey:@"replies"];
                [_items insertObject:marked atIndex:put];
                CGFloat height = [YTCommentCell heightFor:marked width:_measuredWidth];
                [_heights insertObject:[NSNumber numberWithDouble:height] atIndex:put];
                last = marked;
                put++;
            }
            NSString *next = [page objectForKey:@"continuation"];
            if ([next length] > 0 && last != nil) {
                [last setObject:next forKey:YTMoreRepliesKey];
            }
            NSLog(@"[YouTube/Комментарии] Ветка %@: ответов %lu, дальше %@",
                  more ? @"продолжена" : @"раскрыта",
                  (unsigned long)[replies count],
                  ([next length] > 0 && last != nil) ? @"есть" : @"нет");
            [_table reloadData];
            [self loadMoreRepliesInView];
        });
    });
}
- (void)loadMoreRepliesInView {
    if (_loadingReplies) {
        return;
    }
    for (NSIndexPath *path in [_table indexPathsForVisibleRows]) {
        NSUInteger row = (NSUInteger)[path row];
        if (row >= [_items count]) {
            continue;
        }
        NSDictionary *item = [_items objectAtIndex:row];
        NSString *token = [item objectForKey:YTMoreRepliesKey];
        if ([token length] > 0) {
            [self loadReplies:token after:item more:YES];
            return;
        }
    }
}
- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if ([_pager claimOn:scrollView]) {
        [self loadPage:[_pager token]];
    }
    [self loadMoreRepliesInView];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
       shouldReceiveTouch:(UITouch *)touch {
    if (gesture != _tap) {
        return YES;
    }
    UIView *view = [touch view];
    while (view != nil && view != self) {
        if (view == _panel) {
            return NO;
        }
        view = [view superview];
    }
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
        shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
- (void)dragged:(UIPanGestureRecognizer *)gesture {
    if ([gesture state] == UIGestureRecognizerStateBegan) {
        CGFloat where = [gesture locationInView:_panel].y;
        _dragging = (where <= YTSheetGrip) || ([_table contentOffset].y <= 0);
        return;
    }
    if (!_dragging) {
        return;
    }
    CGFloat shift = [gesture translationInView:self].y;
    if (shift < 0) {
        shift = 0;
    }
    if ([gesture state] == UIGestureRecognizerStateChanged) {
        [_table setContentOffset:CGPointZero];
        [_panel setFrame:CGRectOffset(_place, 0, shift)];
        return;
    }
    if ([gesture state] != UIGestureRecognizerStateEnded &&
        [gesture state] != UIGestureRecognizerStateCancelled) {
        return;
    }
    _dragging = NO;
    CGFloat speed = [gesture velocityInView:self].y;
    if (shift > _place.size.height / 3 || speed > 600) {
        [self close];
        return;
    }
    [UIView animateWithDuration:0.2 animations:^{
        [_panel setFrame:_place];
    }];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = [self bounds];
    CGFloat width = bounds.size.width - YTSheetSide * 2;
    CGFloat top = bounds.size.height - YTSheetBottom - YTSheetHeight;
    CGFloat height = YTSheetHeight;
    if (top < 0) {
        height = bounds.size.height - YTSheetBottom;
        top = 0;
    }
    if (_keyboardLift > 0 && ![_composer isHidden]) {
        CGFloat shift = MIN(_keyboardLift, top);
        top -= shift;
        height -= (_keyboardLift - shift);
        CGFloat least = YTSheetGrip + [self composerHeight] + 44;
        if (height < least) {
            height = least;
        }
    }
    _place = CGRectMake(YTSheetSide, top, width, height);
    if (_open && !_dragging) {
        [self layoutPanel];
    }
    [_panel setBackgroundColor:[YTTheme divider]];
    [_gripArea setFrame:CGRectMake(0, 0, width, YTSheetGrip)];
    [_grip setFrame:CGRectMake((width - 40) / 2, YTSheetGrip / 2 - 2, 40, 4)];
    CGRect content = CGRectMake(16, YTSheetGrip, width - 32, height - YTSheetGrip - 18);
    if (![_heading isHidden]) {
        CGFloat titleHeight = ceil([[_heading font] lineHeight]);
        CGFloat subHeight = ceil([[[_filterButton titleLabel] font] lineHeight]);
        CGFloat tall = titleHeight + 2 + subHeight;
        CGFloat left = content.origin.x;
        CGFloat right = content.origin.x + content.size.width;
        [_closeButton setFrame:CGRectMake(right - 34, content.origin.y, 34, tall)];
        CGFloat room = content.size.width - 40;
        [_heading setFrame:CGRectMake(left, content.origin.y, room, titleHeight)];
        CGFloat subTop = content.origin.y + titleHeight + 2;
        CGFloat filterWidth = 0;
        if (![_filterButton isHidden]) {
            filterWidth = MIN(room * 0.7,
                [[_filterButton titleForState:UIControlStateNormal]
                    sizeWithFont:[[_filterButton titleLabel] font]].width + 2);
            [_filterButton setFrame:CGRectMake(left, subTop, filterWidth, subHeight)];
        }
        if (![_viewers isHidden]) {
            CGFloat at = left + filterWidth + (filterWidth > 0 ? 10 : 0);
            [_viewers setFrame:CGRectMake(at, subTop, MAX(0, room - (at - left)),
                                          subHeight)];
        }
        content.origin.y += tall + 10;
        content.size.height -= tall + 10;
    }
    if (![_banner isHidden]) {
        CGFloat inner = content.size.width - 20;
        CGFloat textHeight = YTTextHeight([_bannerText text],
                                          [_bannerText font], inner, 2);
        CGFloat tall = textHeight + 16;
        [_banner setFrame:CGRectMake(content.origin.x, content.origin.y,
                                     content.size.width, tall)];
        [_bannerText setFrame:CGRectMake(10, 8, inner, textHeight)];
        content.origin.y += tall + 8;
        content.size.height -= tall + 8;
    }
    if (![_composer isHidden]) {
        CGFloat tall = [self composerHeight];
        CGFloat top = height - tall;
        [_composer setFrame:CGRectMake(content.origin.x, top,
                                       content.size.width, tall)];
        [self applyComposerTheme];
        [self layoutComposer];
        content.size.height = top - content.origin.y;
    }
    [_table setFrame:content];
    [_status setFrame:content];
    if (_measuredWidth != content.size.width && [_items count] > 0) {
        [_heights removeAllObjects];
        [self measureFrom:0];
        [_table reloadData];
    }
}
@end
