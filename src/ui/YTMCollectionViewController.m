#import "YTMCollectionViewController.h"

#import <QuartzCore/QuartzCore.h>

#import "YTImageLoader.h"
#import "YTMAudioEngine.h"
#import "YTMMiniPlayerBar.h"
#import "YTMModels.h"
#import "YTMNowPlayingViewController.h"
#import "YTMusicApi.h"
#import "YTMViews.h"
#import "YTMetrics.h"
#import "YTRoundedImageView.h"
#import "YTTheme.h"
#import "YTUtil.h"

@interface YTMCollectionViewController () <UITableViewDataSource, UITableViewDelegate, YTMInteractionDelegate>
@end

@implementation YTMCollectionViewController {
    NSString *_browseId;
    NSString *_params;
    NSString *_initialTitle;

    UIView *_navBar;
    YTTappableView *_backBtn;
    UIImageView *_backIcon;
    UILabel *_navTitle;

    UITableView *_table;
    YTStatusView *_status;
    YTMMiniPlayerBar *_miniBar;

    UIView *_heroHeader;
    YTRoundedImageView *_heroArt;
    UILabel *_heroTitle;
    UILabel *_heroSub;
    YTTappableView *_playAllBtn;
    UILabel *_playAllLabel;

    YTMPage *_page;
    NSMutableArray *_listItems;
    NSMutableArray *_shelves;
}

- (id)initWithBrowseId:(NSString *)browseId
                params:(NSString *)params
                 title:(NSString *)title {
    self = [super init];
    if (self != nil) {
        _browseId = [browseId copy];
        _params = [params copy];
        _initialTitle = [title copy];
        _listItems = [NSMutableArray array];
        _shelves = [NSMutableArray array];
    }
    return self;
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

    _navBar = [[UIView alloc] initWithFrame:CGRectZero];
    [_navBar setBackgroundColor:[YTTheme background]];
    [[self view] addSubview:_navBar];

    _backBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_backBtn setHighlights:YES];
    _backIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_backIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_backIcon setImage:YTTintedImage(YTImage(@"ytm_chevron_left"), [YTTheme primaryText])];
    [_backIcon setUserInteractionEnabled:NO];
    [_backBtn addSubview:_backIcon];
    [_navBar addSubview:_backBtn];
    [_backBtn setOnTap:^{ [YTNav pop]; }];

    _navTitle = YTLabel(YTFontSemiBold(18), [YTTheme primaryText], 1);
    [_navTitle setText:(_initialTitle ?: @"")];
    [_navBar addSubview:_navTitle];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    [_table setDataSource:self];
    [_table setDelegate:self];
    [_table setSeparatorStyle:UITableViewCellSeparatorStyleNone];
    [_table setBackgroundColor:[YTTheme background]];
    [_table setBackgroundView:nil];
    [[self view] addSubview:_table];

    _status = [[YTStatusView alloc] initWithFrame:CGRectZero];
    [[self view] addSubview:_status];

    _miniBar = [[YTMMiniPlayerBar alloc] initWithFrame:CGRectZero];
    __weak YTMCollectionViewController *weakSelf = self;
    [_miniBar setOnExpand:^{
        [YTMNowPlayingViewController presentFrom:weakSelf];
    }];
    [[self view] addSubview:_miniBar];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(audioChanged)
                                                 name:YTMAudioStateChangedNotification
                                               object:nil];

    [self loadData];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)audioChanged {
    [_table reloadData];
    [[self view] setNeedsLayout];
}

- (void)loadData {
    [_status showBusy];
    NSString *bid = [_browseId copy];
    NSString *par = [_params copy];

    YTAsync(^{
        YTMPage *page = [YTMusicApi browse:bid params:par];
        YTMain(^{
            if (page == nil || [page.shelves count] == 0) {
                [_status showOffline:@"Не удалось загрузить"
                                hint:@"Проверьте подключение и попробуйте снова"
                         actionTitle:@"Повторить"
                              action:^{ [self loadData]; }];
                return;
            }
            [_status hide];
            _page = page;

            [_listItems removeAllObjects];
            [_shelves removeAllObjects];

            for (YTMShelf *s in page.shelves) {
                if (s.style == YTMShelfList && [s.title length] == 0) {
                    [_listItems addObjectsFromArray:s.items];
                } else {
                    [_shelves addObject:s];
                }
            }

            if ([page.title length] > 0) {
                [_navTitle setText:page.title];
            }
            [self buildHeroHeaderIfNeeded];
            [_table reloadData];
            [[self view] setNeedsLayout];
        });
    });
}

- (void)buildHeroHeaderIfNeeded {
    if ([_page.headerImageUrl length] == 0 && [_page.playAllVideoId length] == 0) {
        [_table setTableHeaderView:nil];
        return;
    }

    CGFloat w = [[self view] bounds].size.width;
    if (w < 200) { w = 320; }

    _heroHeader = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 300)];
    [_heroHeader setBackgroundColor:[UIColor clearColor]];

    CGFloat artSide = MIN(200, w - 80);
    _heroArt = [[YTRoundedImageView alloc] initWithFrame:CGRectMake((w - artSide) / 2.0, 12, artSide, artSide)];
    [_heroArt setCircular:_page.isArtistHeader];
    [_heroArt setCornerRadius:_page.isArtistHeader ? 0 : 8];
    [_heroArt setPlaceholderColor:[YTTheme surfaceAlt]];
    [YTImageLoader loadInto:_heroArt url:_page.headerImageUrl targetWidth:320];
    [_heroHeader addSubview:_heroArt];

    CGFloat y = 12 + artSide + 14;
    _heroTitle = YTLabel(YTMFontDisplayBold(22), [YTTheme primaryText], 2);
    [_heroTitle setTextAlignment:NSTextAlignmentCenter];
    [_heroTitle setText:(_page.title ?: @"")];
    CGFloat minHeroH = ceil([[_heroTitle font] lineHeight]);
    CGFloat th = YTTextHeight([_heroTitle text], [_heroTitle font], w - 32, 2);
    [_heroTitle setFrame:CGRectMake(16, y, w - 32, MAX(minHeroH, th))];
    [_heroHeader addSubview:_heroTitle];
    y += MAX(minHeroH, th) + 4;

    if ([_page.subtitle length] > 0) {
        _heroSub = YTLabel(YTFontRegular(13), [YTTheme secondaryText], 2);
        [_heroSub setTextAlignment:NSTextAlignmentCenter];
        [_heroSub setText:_page.subtitle];
        CGFloat sh = YTTextHeight(_page.subtitle, [_heroSub font], w - 32, 2);
        [_heroSub setFrame:CGRectMake(16, y, w - 32, MAX(18, sh))];
        [_heroHeader addSubview:_heroSub];
        y += MAX(18, sh) + 14;
    } else {
        y += 10;
    }

    if ([_listItems count] > 0 || [_page.playAllPlaylistId length] > 0 || [_page.playAllVideoId length] > 0) {
        _playAllBtn = [[YTTappableView alloc] initWithFrame:CGRectMake((w - 168) / 2.0, y, 168, 40)];
        [_playAllBtn setBackgroundColor:[YTTheme primaryActionBackground]];
        [[_playAllBtn layer] setCornerRadius:20];
        _playAllLabel = YTLabel(YTFontSemiBold(15), [YTTheme primaryActionForeground], 1);
        [_playAllLabel setText:@"Слушать"];
        [_playAllLabel setTextAlignment:NSTextAlignmentCenter];
        [_playAllLabel setFrame:CGRectMake(0, 0, 168, 40)];
        [_playAllBtn addSubview:_playAllLabel];
        [_heroHeader addSubview:_playAllBtn];

        __weak YTMCollectionViewController *weakSelf = self;
        [_playAllBtn setOnTap:^{
            [weakSelf playAll];
        }];
        y += 54;
    }

    [_heroHeader setFrame:CGRectMake(0, 0, w, y)];
    [_table setTableHeaderView:_heroHeader];
}

- (void)playAll {
    if ([_listItems count] > 0) {
        [[YTMAudioEngine shared] playItems:_listItems atIndex:0];
        [YTMNowPlayingViewController presentFrom:self];
    } else if ([_page.playAllPlaylistId length] > 0 || [_page.playAllVideoId length] > 0) {
        YTMItem *item = [[YTMItem alloc] init];
        item.videoId = _page.playAllVideoId;
        item.playlistId = _page.playAllPlaylistId;
        item.title = _page.title;
        item.thumbnail = _page.headerImageUrl;
        [[YTMAudioEngine shared] playItem:item];
        [YTMNowPlayingViewController presentFrom:self];
    }
}

#pragma mark Таблица

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return ([_listItems count] > 0 ? 1 : 0) + (NSInteger)[_shelves count];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if ([_listItems count] > 0 && section == 0) {
        return (NSInteger)[_listItems count];
    }
    return 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([_listItems count] > 0 && indexPath.section == 0) {
        return 62;
    }
    NSInteger si = indexPath.section - ([_listItems count] > 0 ? 1 : 0);
    YTMShelf *shelf = [_shelves objectAtIndex:(NSUInteger)si];
    return [YTMShelfCell heightForShelf:shelf width:tableView.bounds.size.width];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([_listItems count] > 0 && indexPath.section == 0) {
        static NSString *rowId = @"YTMColRow";
        YTMTrackRowCell *cell = [tableView dequeueReusableCellWithIdentifier:rowId];
        if (cell == nil) {
            cell = [[YTMTrackRowCell alloc] initWithStyle:UITableViewCellStyleDefault
                                          reuseIdentifier:rowId];
        }
        [cell setShowsTrackIndex:([_listItems count] > 0 && [[_listItems objectAtIndex:0] thumbnail].length == 0)];
        YTMItem *it = [_listItems objectAtIndex:(NSUInteger)indexPath.row];
        NSString *curId = [YTMAudioEngine shared].currentItem.videoId;
        BOOL isCur = ([curId length] > 0 && [curId isEqualToString:it.videoId]);
        [cell bind:it index:indexPath.row isCurrent:isCur];
        return cell;
    }

    static NSString *shelfId = @"YTMColShelf";
    YTMShelfCell *cell = [tableView dequeueReusableCellWithIdentifier:shelfId];
    if (cell == nil) {
        cell = [[YTMShelfCell alloc] initWithStyle:UITableViewCellStyleDefault
                                   reuseIdentifier:shelfId];
    }
    [cell setDelegate:self];
    NSInteger si = indexPath.section - ([_listItems count] > 0 ? 1 : 0);
    YTMShelf *shelf = [_shelves objectAtIndex:(NSUInteger)si];
    [cell bindShelf:shelf width:tableView.bounds.size.width];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([_listItems count] > 0 && indexPath.section == 0) {
        YTMItem *it = [_listItems objectAtIndex:(NSUInteger)indexPath.row];
        if ([it isPlayable]) {
            [[YTMAudioEngine shared] playItems:_listItems atIndex:indexPath.row];
            [YTMNowPlayingViewController presentFrom:self];
        } else if ([it.browseId length] > 0) {
            YTMCollectionViewController *vc =
                [[YTMCollectionViewController alloc] initWithBrowseId:it.browseId
                                                               params:it.params
                                                                title:it.title];
            [YTNav push:vc];
        }
    }
}

#pragma mark YTMInteractionDelegate

- (void)ytmDidTapItem:(YTMItem *)item inShelf:(YTMShelf *)shelf atIndex:(NSInteger)index {
    if ([item isPlayable]) {
        if (shelf.style == YTMShelfQuickPicks || shelf.style == YTMShelfList) {
            [[YTMAudioEngine shared] playItems:shelf.items atIndex:index];
        } else {
            [[YTMAudioEngine shared] playItem:item];
        }
        [YTMNowPlayingViewController presentFrom:self];
    } else if ([item.browseId length] > 0) {
        YTMCollectionViewController *vc =
            [[YTMCollectionViewController alloc] initWithBrowseId:item.browseId
                                                           params:item.params
                                                            title:item.title];
        [YTNav push:vc];
    } else if ([item.playlistId length] > 0) {
        [[YTMAudioEngine shared] playPlaylist:item.playlistId browseId:nil];
        [YTMNowPlayingViewController presentFrom:self];
    }
}

- (void)ytmDidTapMoreForShelf:(YTMShelf *)shelf {
    if ([shelf.browseId length] > 0) {
        YTMCollectionViewController *vc =
            [[YTMCollectionViewController alloc] initWithBrowseId:shelf.browseId
                                                           params:shelf.params
                                                            title:shelf.title];
        [YTNav push:vc];
    }
}

#pragma mark Раскладка

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect box = [[self view] bounds];
    CGFloat topY = YTStatusBarHeight();
    CGFloat navH = 52;

    [_navBar setFrame:CGRectMake(0, topY, box.size.width, navH)];
    [_backBtn setFrame:CGRectMake(4, 4, 44, 44)];
    [_backIcon setFrame:CGRectMake(10, 10, 24, 24)];
    [_navTitle setFrame:CGRectMake(52, 0, box.size.width - 68, navH)];

    BOOL hasMini = [[YTMAudioEngine shared] hasActiveTrack];
    CGFloat miniH = hasMini ? YTMMiniPlayerBarHeight : 0;
    [_miniBar setHidden:!hasMini];
    if (hasMini) {
        [_miniBar setFrame:CGRectMake(0, box.size.height - miniH, box.size.width, miniH)];
    }

    CGRect body = CGRectMake(0, topY + navH, box.size.width,
                             MAX(0, box.size.height - (topY + navH) - miniH));
    [_table setFrame:body];
    [_status setFrame:body];
}

@end
