#import "YTMLibraryView.h"

#import <QuartzCore/QuartzCore.h>

#import "YTAuth.h"
#import "YTMAudioEngine.h"
#import "YTMCollectionViewController.h"
#import "YTMModels.h"
#import "YTMNowPlayingViewController.h"
#import "YTMusicApi.h"
#import "YTMViews.h"
#import "YTMetrics.h"
#import "YTSimpleScreens.h"
#import "YTTheme.h"
#import "YTUtil.h"
#import "YTWebAuth.h"

@interface YTMLibraryView () <UITableViewDataSource, UITableViewDelegate, YTMInteractionDelegate>
@end

@implementation YTMLibraryView {
    YTMChipsBar *_chipsBar;
    UITableView *_table;
    YTRefreshHeader *_refresh;
    YTStatusView *_status;

    UIView *_guestHeader;
    UILabel *_guestTitle;
    UILabel *_guestHint;
    YTTappableView *_loginBtn;
    UILabel *_loginLabel;

    NSArray *_chips;
    NSString *_activeBrowseId;
    NSMutableArray *_items;
    NSMutableArray *_shelves;
    YTGeneration *_gen;
    BOOL _loaded;
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self == nil) {
        return nil;
    }

    _gen = [[YTGeneration alloc] init];
    _items = [NSMutableArray array];
    _shelves = [NSMutableArray array];
    _activeBrowseId = @"FEmusic_library_landing";

    [self setBackgroundColor:[YTTheme background]];

    [self setupChips];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    [_table setDataSource:self];
    [_table setDelegate:self];
    [_table setSeparatorStyle:UITableViewCellSeparatorStyleNone];
    [_table setBackgroundColor:[YTTheme background]];
    [_table setBackgroundView:nil];
    [self addSubview:_table];

    __weak YTMLibraryView *weakSelf = self;
    _refresh = [YTRefreshHeader attachedTo:_table action:^{
        [weakSelf reload];
    }];

    _status = [[YTStatusView alloc] initWithFrame:CGRectZero];
    [self addSubview:_status];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(authChanged)
                                                 name:YTWebAuthChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(historyChanged)
                                                 name:YTMAudioHistoryChangedNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(audioChanged)
                                                 name:YTMAudioStateChangedNotification
                                               object:nil];

    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupChips {
    NSArray *defs = @[
        @[@"Обзор", @"FEmusic_library_landing"],
        @[@"Плейлисты", @"FEmusic_liked_playlists"],
        @[@"Понравившиеся", @"FEmusic_liked_videos"],
        @[@"Альбомы", @"FEmusic_liked_albums"],
        @[@"Исполнители", @"FEmusic_library_corpus_track_artists"],
        @[@"История", @"FEmusic_history"]
    ];

    NSMutableArray *list = [NSMutableArray array];
    for (NSArray *pair in defs) {
        YTMChip *c = [[YTMChip alloc] init];
        c.title = [pair objectAtIndex:0];
        c.browseId = [pair objectAtIndex:1];
        c.selected = [c.browseId isEqualToString:_activeBrowseId];
        [list addObject:c];
    }
    _chips = list;

    _chipsBar = [[YTMChipsBar alloc] initWithFrame:CGRectZero];
    [_chipsBar setChips:_chips];
    NSArray *chipsList = _chips;
    __weak YTMLibraryView *weakSelf = self;
    [_chipsBar setOnSelect:^(YTMChip *chip, NSInteger idx) {
        for (YTMChip *c in chipsList) {
            c.selected = (c == chip);
        }
        [weakSelf selectChip:chip];
    }];
    [self addSubview:_chipsBar];
}

- (void)selectChip:(YTMChip *)chip {
    _activeBrowseId = [chip.browseId copy];
    [_chipsBar applyTheme];
    [self reload];
}

- (void)activate {
    if (!_loaded) {
        _loaded = YES;
        [self reload];
    }
}

- (void)authChanged {
    if (_loaded) {
        [self reload];
    }
}

- (void)historyChanged {
    if (_loaded && ![YTWebAuth isSignedIn]) {
        [self reload];
    }
}

- (void)audioChanged {
    [_table reloadData];
}

- (void)applyTheme {
    [self setBackgroundColor:[YTTheme background]];
    [_table setBackgroundColor:[YTTheme background]];
    [_chipsBar applyTheme];
    [self updateGuestHeader];
    [_table reloadData];
}

- (void)updateGuestHeader {
    if ([YTWebAuth isSignedIn]) {
        [_table setTableHeaderView:nil];
        return;
    }

    CGFloat w = [self bounds].size.width;
    if (w < 200) { w = 320; }

    if (_guestHeader == nil) {
        _guestHeader = [[UIView alloc] initWithFrame:CGRectMake(0, 0, w, 138)];
        _guestTitle = YTLabel(YTMFontDisplayBold(17), [YTTheme primaryText], 1);
        [_guestTitle setText:@"Войдите в аккаунт Google"];
        [_guestHeader addSubview:_guestTitle];

        _guestHint = YTLabel(YTFontRegular(13), [YTTheme secondaryText], 2);
        [_guestHint setText:@"Плейлисты, лайки и облачная история появятся после входа через браузер."];
        [_guestHeader addSubview:_guestHint];

        _loginBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
        [[_loginBtn layer] setCornerRadius:18];
        _loginLabel = YTLabel(YTMFontDisplaySemiBold(14), [YTTheme primaryActionForeground], 1);
        [_loginLabel setText:@"Войти"];
        [_loginLabel setTextAlignment:NSTextAlignmentCenter];
        [_loginBtn addSubview:_loginLabel];
        __weak YTMLibraryView *weakLib = self;
        [_loginBtn setOnTap:^{
            YTChallengeViewController *login = [[YTChallengeViewController alloc] initForLoginWithDone:^{
                [weakLib reload];
            }];
            [YTNav push:login];
        }];
        [_guestHeader addSubview:_loginBtn];
    }

    [_guestHeader setFrame:CGRectMake(0, 0, w, 138)];
    [_guestTitle setTextColor:[YTTheme primaryText]];
    [_guestTitle setFrame:CGRectMake(16, 12, w - 32, 22)];
    [_guestHint setTextColor:[YTTheme secondaryText]];
    [_guestHint setFrame:CGRectMake(16, 38, w - 32, 36)];
    [_loginBtn setBackgroundColor:[YTTheme primaryActionBackground]];
    [_loginBtn setFrame:CGRectMake(16, 84, 124, 36)];
    [_loginLabel setTextColor:[YTTheme primaryActionForeground]];
    [_loginLabel setFrame:CGRectMake(0, 0, 124, 36)];

    [_table setTableHeaderView:_guestHeader];
}

- (void)reload {
    [self updateGuestHeader];

    if (![YTWebAuth isSignedIn]) {
        [_refresh finish];
        [_status hide];
        [_shelves removeAllObjects];
        [_items removeAllObjects];
        [_items addObjectsFromArray:[YTMAudioEngine recentHistory]];
        [_table reloadData];
        return;
    }

    if ([_shelves count] == 0 && [_items count] == 0 && ![_refresh isRefreshing]) {
        [_status showBusy];
    }

    NSInteger g = [_gen next];
    NSString *bid = [_activeBrowseId copy];

    YTAsync(^{
        YTMPage *page = [YTMusicApi browse:bid params:nil];
        YTMain(^{
            [_refresh finish];
            if (![_gen isCurrent:g]) {
                return;
            }
            [_status hide];
            [_shelves removeAllObjects];
            [_items removeAllObjects];

            for (YTMShelf *s in page.shelves) {
                if (s.style == YTMShelfList && [s.title length] == 0) {
                    [_items addObjectsFromArray:s.items];
                } else {
                    [_shelves addObject:s];
                }
            }

            if ([_shelves count] == 0 && [_items count] == 0) {
                [_items addObjectsFromArray:[YTMAudioEngine recentHistory]];
            }
            [_table reloadData];
        });
    });
}

#pragma mark Таблица

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return ([_items count] > 0 ? 1 : 0) + (NSInteger)[_shelves count];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if ([_items count] > 0 && section == 0) {
        return (NSInteger)[_items count];
    }
    return 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([_items count] > 0 && indexPath.section == 0) {
        return 62;
    }
    NSInteger si = indexPath.section - ([_items count] > 0 ? 1 : 0);
    YTMShelf *s = [_shelves objectAtIndex:(NSUInteger)si];
    return [YTMShelfCell heightForShelf:s width:tableView.bounds.size.width];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([_items count] > 0 && indexPath.section == 0) {
        static NSString *rowId = @"YTMLibRow";
        YTMTrackRowCell *cell = [tableView dequeueReusableCellWithIdentifier:rowId];
        if (cell == nil) {
            cell = [[YTMTrackRowCell alloc] initWithStyle:UITableViewCellStyleDefault
                                          reuseIdentifier:rowId];
        }
        YTMItem *it = [_items objectAtIndex:(NSUInteger)indexPath.row];
        NSString *curId = [YTMAudioEngine shared].currentItem.videoId;
        BOOL isCur = ([curId length] > 0 && [curId isEqualToString:it.videoId]);
        [cell bind:it index:indexPath.row isCurrent:isCur];
        return cell;
    }

    static NSString *shelfId = @"YTMLibShelf";
    YTMShelfCell *cell = [tableView dequeueReusableCellWithIdentifier:shelfId];
    if (cell == nil) {
        cell = [[YTMShelfCell alloc] initWithStyle:UITableViewCellStyleDefault
                                   reuseIdentifier:shelfId];
    }
    [cell setDelegate:self];
    NSInteger si = indexPath.section - ([_items count] > 0 ? 1 : 0);
    YTMShelf *s = [_shelves objectAtIndex:(NSUInteger)si];
    [cell bindShelf:s width:tableView.bounds.size.width];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([_items count] > 0 && indexPath.section == 0) {
        YTMItem *it = [_items objectAtIndex:(NSUInteger)indexPath.row];
        if ([it isPlayable]) {
            [[YTMAudioEngine shared] playItems:_items atIndex:indexPath.row];
            [YTMNowPlayingViewController presentFrom:[YTNav controller]];
        } else if ([it.browseId length] > 0) {
            YTMCollectionViewController *vc =
                [[YTMCollectionViewController alloc] initWithBrowseId:it.browseId
                                                               params:it.params
                                                                title:it.title];
            [YTNav push:vc];
        }
    }
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [_refresh followScroll];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    [_refresh releaseScroll];
}

#pragma mark YTMInteractionDelegate

- (void)ytmDidTapItem:(YTMItem *)item inShelf:(YTMShelf *)shelf atIndex:(NSInteger)index {
    if ([item isPlayable]) {
        [[YTMAudioEngine shared] playItems:shelf.items atIndex:index];
        [YTMNowPlayingViewController presentFrom:[YTNav controller]];
    } else if ([item.browseId length] > 0) {
        YTMCollectionViewController *vc =
            [[YTMCollectionViewController alloc] initWithBrowseId:item.browseId
                                                           params:item.params
                                                            title:item.title];
        [YTNav push:vc];
    } else if ([item.playlistId length] > 0) {
        [[YTMAudioEngine shared] playPlaylist:item.playlistId browseId:nil];
        [YTMNowPlayingViewController presentFrom:[YTNav controller]];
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

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect box = [self bounds];
    [_chipsBar setFrame:CGRectMake(0, 0, box.size.width, 46)];
    CGRect body = CGRectMake(0, 46, box.size.width, MAX(0, box.size.height - 46));
    [_table setFrame:body];
    [_status setFrame:body];
    [self updateGuestHeader];
}

@end
