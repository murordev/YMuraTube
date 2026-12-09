#import "YTMSearchViewController.h"

#import <QuartzCore/QuartzCore.h>

#import "YTMAudioEngine.h"
#import "YTMCollectionViewController.h"
#import "YTMMiniPlayerBar.h"
#import "YTMModels.h"
#import "YTMNowPlayingViewController.h"
#import "YTMusicApi.h"
#import "YTMViews.h"
#import "YTMetrics.h"
#import "YTSimpleScreens.h"
#import "YTTheme.h"
#import "YTUtil.h"

@interface YTMSearchViewController () <UITextFieldDelegate, UITableViewDataSource, UITableViewDelegate, YTMInteractionDelegate>
@end

@implementation YTMSearchViewController {
    UIView *_topBar;
    YTTappableView *_backBtn;
    UIImageView *_backIcon;
    UIView *_inputBox;
    YTTextField *_field;
    YTTappableView *_clearBtn;
    UIImageView *_clearIcon;

    YTMChipsBar *_chipsBar;
    UITableView *_table;
    YTStatusView *_status;
    YTMMiniPlayerBar *_miniBar;

    NSArray *_suggestions;
    YTMPage *_resultPage;
    NSString *_lastQuery;
    NSString *_selectedParams;
    YTGeneration *_gen;
    BOOL _showingSuggestions;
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

    _gen = [[YTGeneration alloc] init];
    _showingSuggestions = YES;
    [[self view] setBackgroundColor:[YTTheme background]];

    _topBar = [[UIView alloc] initWithFrame:CGRectZero];
    [_topBar setBackgroundColor:[YTTheme background]];
    [[self view] addSubview:_topBar];

    _backBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    [_backBtn setHighlights:YES];
    _backIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_backIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_backIcon setImage:YTTintedImage(YTImage(@"ytm_chevron_left"), [YTTheme primaryText])];
    [_backIcon setUserInteractionEnabled:NO];
    [_backBtn addSubview:_backIcon];
    [_backBtn setOnTap:^{ [YTNav pop]; }];
    [_topBar addSubview:_backBtn];

    _inputBox = [[UIView alloc] initWithFrame:CGRectZero];
    [_inputBox setBackgroundColor:[YTTheme surface]];
    [[_inputBox layer] setCornerRadius:18];
    [_topBar addSubview:_inputBox];

    _field = [[YTTextField alloc] initWithFrame:CGRectZero];
    [_field setDelegate:self];
    [_field setFont:YTFontRegular(15)];
    [_field setTextColor:[YTTheme primaryText]];
    [_field setPlaceholderColor:[YTTheme secondaryText]];
    [_field setPlaceholder:@"Поиск треков, альбомов, исполнителей"];
    [_field setReturnKeyType:UIReturnKeySearch];
    [_field setAutocorrectionType:UITextAutocorrectionTypeNo];
    [_field addTarget:self action:@selector(textChanged) forControlEvents:UIControlEventEditingChanged];
    [_inputBox addSubview:_field];

    _clearBtn = [[YTTappableView alloc] initWithFrame:CGRectZero];
    _clearIcon = [[UIImageView alloc] initWithFrame:CGRectZero];
    [_clearIcon setContentMode:UIViewContentModeScaleAspectFit];
    [_clearIcon setImage:YTTintedImage(YTImage(@"ytm_close"), [YTTheme secondaryText])];
    [_clearIcon setUserInteractionEnabled:NO];
    [_clearBtn addSubview:_clearIcon];
    [_clearBtn setHidden:YES];
    __weak YTMSearchViewController *weakSelf = self;
    [_clearBtn setOnTap:^{
        [weakSelf clearText];
    }];
    [_inputBox addSubview:_clearBtn];

    _chipsBar = [[YTMChipsBar alloc] initWithFrame:CGRectZero];
    [_chipsBar setHidden:YES];
    [_chipsBar setOnSelect:^(YTMChip *chip, NSInteger idx) {
        [weakSelf selectFilterChip:chip];
    }];
    [[self view] addSubview:_chipsBar];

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
    [_miniBar setOnExpand:^{ [YTMNowPlayingViewController presentFrom:weakSelf]; }];
    [[self view] addSubview:_miniBar];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(audioChanged)
                                                 name:YTMAudioStateChangedNotification
                                               object:nil];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if ([_lastQuery length] == 0) {
        [_field becomeFirstResponder];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)audioChanged {
    [_table reloadData];
    [[self view] setNeedsLayout];
}

- (void)clearText {
    [_field setText:@""];
    [_clearBtn setHidden:YES];
    _suggestions = @[];
    _showingSuggestions = YES;
    [_chipsBar setHidden:YES];
    [_table reloadData];
    [[self view] setNeedsLayout];
}

- (void)textChanged {
    NSString *q = [_field text];
    [_clearBtn setHidden:([q length] == 0)];

    if ([q length] == 0) {
        _suggestions = @[];
        _showingSuggestions = YES;
        [_chipsBar setHidden:YES];
        [_table reloadData];
        [[self view] setNeedsLayout];
        return;
    }

    _showingSuggestions = YES;
    NSInteger g = [_gen next];
    YTAsync(^{
        NSArray *sugs = [YTMusicApi searchSuggestions:q];
        YTMain(^{
            if (![_gen isCurrent:g]) {
                return;
            }
            _suggestions = sugs;
            [_table reloadData];
        });
    });
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    NSString *q = [[textField text] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([q length] > 0) {
        [self performSearch:q params:nil];
    }
    return YES;
}

- (void)selectFilterChip:(YTMChip *)chip {
    if ([_lastQuery length] == 0) {
        return;
    }
    NSString *p = chip.selected ? nil : chip.params;
    [self performSearch:_lastQuery params:p];
}

- (void)performSearch:(NSString *)query params:(NSString *)params {
    [_field resignFirstResponder];
    [_field setText:query];
    [_clearBtn setHidden:NO];
    _lastQuery = [query copy];
    _selectedParams = [params copy];
    _showingSuggestions = NO;

    [_status showBusy];
    NSInteger g = [_gen next];

    YTAsync(^{
        YTMPage *page = [YTMusicApi search:query params:params];
        YTMain(^{
            if (![_gen isCurrent:g]) {
                return;
            }
            [_status hide];
            _resultPage = page;
            if ([page.chips count] > 0) {
                [_chipsBar setChips:page.chips];
                [_chipsBar setHidden:NO];
            } else {
                [_chipsBar setHidden:YES];
            }
            [_table reloadData];
            [[self view] setNeedsLayout];
        });
    });
}

#pragma mark Таблица

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    if (_showingSuggestions) {
        return 1;
    }
    return (NSInteger)[_resultPage.shelves count];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (_showingSuggestions) {
        return (NSInteger)[_suggestions count];
    }
    YTMShelf *shelf = [_resultPage.shelves objectAtIndex:(NSUInteger)section];
    if (shelf.style == YTMShelfList) {
        return (NSInteger)[shelf.items count];
    }
    return 1;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (_showingSuggestions) {
        return 46;
    }
    YTMShelf *shelf = [_resultPage.shelves objectAtIndex:(NSUInteger)indexPath.section];
    if (shelf.style == YTMShelfList) {
        return 64;
    }
    return [YTMShelfCell heightForShelf:shelf width:tableView.bounds.size.width];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (_showingSuggestions) {
        static NSString *sugId = @"YTMSug";
        UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:sugId];
        if (cell == nil) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault
                                          reuseIdentifier:sugId];
            [cell setSelectionStyle:UITableViewCellSelectionStyleNone];
            [cell setBackgroundColor:[UIColor clearColor]];
            [[cell textLabel] setFont:YTFontRegular(15)];
            [[cell textLabel] setTextColor:[YTTheme primaryText]];
        }
        [[cell imageView] setImage:YTTintedImage(YTImage(@"ytm_search"), [YTTheme secondaryText])];
        [[cell textLabel] setText:[_suggestions objectAtIndex:(NSUInteger)indexPath.row]];
        return cell;
    }

    YTMShelf *shelf = [_resultPage.shelves objectAtIndex:(NSUInteger)indexPath.section];
    if (shelf.style == YTMShelfList) {
        static NSString *rowId = @"YTMSearchRow";
        YTMTrackRowCell *cell = [tableView dequeueReusableCellWithIdentifier:rowId];
        if (cell == nil) {
            cell = [[YTMTrackRowCell alloc] initWithStyle:UITableViewCellStyleDefault
                                          reuseIdentifier:rowId];
        }
        YTMItem *it = [shelf.items objectAtIndex:(NSUInteger)indexPath.row];
        NSString *curId = [YTMAudioEngine shared].currentItem.videoId;
        BOOL isCur = ([curId length] > 0 && [curId isEqualToString:it.videoId]);
        [cell bind:it index:indexPath.row isCurrent:isCur];
        return cell;
    }

    static NSString *shelfId = @"YTMSearchShelf";
    YTMShelfCell *cell = [tableView dequeueReusableCellWithIdentifier:shelfId];
    if (cell == nil) {
        cell = [[YTMShelfCell alloc] initWithStyle:UITableViewCellStyleDefault
                                   reuseIdentifier:shelfId];
    }
    [cell setDelegate:self];
    [cell bindShelf:shelf width:tableView.bounds.size.width];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (_showingSuggestions) {
        NSString *q = [_suggestions objectAtIndex:(NSUInteger)indexPath.row];
        [self performSearch:q params:nil];
        return;
    }

    YTMShelf *shelf = [_resultPage.shelves objectAtIndex:(NSUInteger)indexPath.section];
    if (shelf.style == YTMShelfList) {
        YTMItem *it = [shelf.items objectAtIndex:(NSUInteger)indexPath.row];
        [self openItem:it];
    }
}

- (void)openItem:(YTMItem *)item {
    if ([item isPlayable]) {
        [[YTMAudioEngine shared] playItem:item];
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

- (void)ytmDidTapItem:(YTMItem *)item inShelf:(YTMShelf *)shelf atIndex:(NSInteger)index {
    [self openItem:item];
}

#pragma mark Раскладка

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect box = [[self view] bounds];
    CGFloat topY = YTStatusBarHeight();
    CGFloat topH = 54;

    [_topBar setFrame:CGRectMake(0, topY, box.size.width, topH)];
    [_backBtn setFrame:CGRectMake(4, 5, 44, 44)];
    [_backIcon setFrame:CGRectMake(10, 10, 24, 24)];

    CGFloat inX = 52;
    CGFloat inW = MAX(100, box.size.width - inX - 16);
    [_inputBox setFrame:CGRectMake(inX, 9, inW, 36)];
    [_clearBtn setFrame:CGRectMake(inW - 36, 0, 36, 36)];
    [_clearIcon setFrame:CGRectMake(9, 9, 18, 18)];
    [_field setFrame:CGRectMake(14, 2, MAX(40, inW - 50), 32)];

    CGFloat y = topY + topH;
    if (![_chipsBar isHidden]) {
        [_chipsBar setFrame:CGRectMake(0, y, box.size.width, 46)];
        y += 46;
    }

    BOOL hasMini = [[YTMAudioEngine shared] hasActiveTrack];
    CGFloat miniH = hasMini ? YTMMiniPlayerBarHeight : 0;
    [_miniBar setHidden:!hasMini];
    if (hasMini) {
        [_miniBar setFrame:CGRectMake(0, box.size.height - miniH, box.size.width, miniH)];
    }

    CGRect body = CGRectMake(0, y, box.size.width, MAX(0, box.size.height - y - miniH));
    [_table setFrame:body];
    [_status setFrame:body];
}

@end
