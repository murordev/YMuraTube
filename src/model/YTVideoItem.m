#import "YTVideoItem.h"
#import "YTJson.h"
#import "YTSettings.h"
static NSArray *YTVideoRendererNames(void) {
    static NSArray *names = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = [[NSArray alloc] initWithObjects:
            @"videoRenderer",
            @"gridVideoRenderer",
            @"compactVideoRenderer",
            @"playlistVideoRenderer",
            @"playlistPanelVideoRenderer",
            @"lockupViewModel",
            @"tileRenderer",
            nil];
    });
    return names;
}
static BOOL YTLooksLikePlaylistId(NSString *identifier) {
    static NSArray *prefixes = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        prefixes = [[NSArray alloc] initWithObjects:
            @"RD", @"PL", @"VL", @"LL", @"WL", @"UL", @"OLA", @"FL", nil];
    });
    if ([identifier length] < 10) {
        return NO;
    }
    for (NSString *prefix in prefixes) {
        if ([identifier hasPrefix:prefix]) {
            return YES;
        }
    }
    return NO;
}
static NSString *YTLockupThumbnail(NSDictionary *renderer, NSInteger minWidth) {
    NSDictionary *content = [YTJson objectIn:renderer key:@"contentImage"];
    if (content == nil) {
        return nil;
    }
    NSDictionary *view = [YTJson objectIn:content key:@"thumbnailViewModel"];
    if (view == nil) {
        NSDictionary *stack = [YTJson objectIn:content key:@"collectionThumbnailViewModel"];
        view = [YTJson objectIn:[YTJson objectIn:stack key:@"primaryThumbnail"]
                            key:@"thumbnailViewModel"];
    }
    if (view == nil) {
        return nil;
    }
    return [YTJson thumbnailIn:[YTJson objectIn:view key:@"image"]
                           key:@"sources"
                      minWidth:minWidth];
}
static NSArray *YTLockupTextRows(NSDictionary *renderer) {
    NSDictionary *holder = [YTJson findFirst:@"contentMetadataViewModel"
                                          in:renderer limit:600];
    NSArray *rows = [YTJson arrayIn:holder key:@"metadataRows"];
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger row = 0; row < [rows count]; row++) {
        NSArray *parts = [YTJson arrayIn:[YTJson objectAt:rows index:row]
                                     key:@"metadataParts"];
        if ([parts count] > 0) {
            [out addObject:[NSNumber numberWithUnsignedInteger:row]];
        }
    }
    return out;
}
static NSString *YTLockupMetadataPart(NSDictionary *renderer,
                                      NSUInteger row, NSUInteger part);
static NSUInteger YTLockupPartsIn(NSDictionary *renderer, NSUInteger row) {
    NSDictionary *holder = [YTJson findFirst:@"contentMetadataViewModel"
                                          in:renderer limit:600];
    NSArray *rows = [YTJson arrayIn:holder key:@"metadataRows"];
    if (row >= [rows count]) {
        return 0;
    }
    return [[YTJson arrayIn:[YTJson objectAt:rows index:row]
                        key:@"metadataParts"] count];
}
static NSInteger YTLockupAuthorRow(NSDictionary *renderer, NSString **name) {
    NSDictionary *holder = [YTJson findFirst:@"contentMetadataViewModel"
                                          in:renderer limit:600];
    NSArray *rows = [YTJson arrayIn:holder key:@"metadataRows"];
    for (NSUInteger row = 0; row < [rows count]; row++) {
        NSArray *parts = [YTJson arrayIn:[YTJson objectAt:rows index:row]
                                     key:@"metadataParts"];
        for (NSUInteger index = 0; index < [parts count]; index++) {
            NSDictionary *part = [YTJson objectAt:parts index:index];
            NSDictionary *browse = [YTJson findFirst:@"browseEndpoint"
                                                  in:part limit:200];
            NSString *browseId = [YTJson textIn:browse key:@"browseId"];
            if (![browseId hasPrefix:@"UC"]) {
                continue;
            }
            NSString *text = [YTJson renderedText:part key:@"text"];
            if ([text length] == 0) {
                continue;
            }
            if (name != NULL) { *name = text; }
            return (NSInteger)row;
        }
    }
    NSArray *textRows = YTLockupTextRows(renderer);
    if ([textRows count] < 2) {
        return -1;
    }
    NSInteger numbers = -1;
    for (NSNumber *row in textRows) {
        if (YTLockupPartsIn(renderer, [row unsignedIntegerValue]) > 1) {
            numbers = (NSInteger)[row unsignedIntegerValue];
        }
    }
    if (numbers < 0) {
        return -1;
    }
    NSInteger before = -1;
    for (NSNumber *row in textRows) {
        if ((NSInteger)[row unsignedIntegerValue] < numbers) {
            before = (NSInteger)[row unsignedIntegerValue];
        }
    }
    if (before < 0) {
        return -1;
    }
    NSString *found = YTLockupMetadataPart(renderer, (NSUInteger)before, 0);
    if ([found length] == 0) {
        return -1;
    }
    if (name != NULL) { *name = found; }
    return before;
}
static NSString *YTLockupMetadataPart(NSDictionary *renderer,
                                      NSUInteger row, NSUInteger part) {
    NSDictionary *holder = [YTJson findFirst:@"contentMetadataViewModel"
                                          in:renderer limit:600];
    NSArray *rows = [YTJson arrayIn:holder key:@"metadataRows"];
    if (row >= [rows count]) {
        return nil;
    }
    NSArray *parts = [YTJson arrayIn:[YTJson objectAt:rows index:row] key:@"metadataParts"];
    if (part >= [parts count]) {
        return nil;
    }
    return [YTJson renderedText:[YTJson objectAt:parts index:part] key:@"text"];
}
NSString *YTTileLineText(NSDictionary *line, NSInteger index) {
    NSArray *items = [YTJson arrayIn:[YTJson objectIn:line key:@"lineRenderer"] key:@"items"];
    NSInteger count = (NSInteger)[items count];
    NSInteger resolved = index < 0 ? count + index : index;
    if (resolved < 0 || resolved >= count) {
        return nil;
    }
    NSDictionary *item = [YTJson objectAt:items index:(NSUInteger)resolved];
    return [YTJson renderedText:[YTJson objectIn:item key:@"lineItemRenderer"] key:@"text"];
}
static NSTimeInterval YTSecondsInDuration(NSString *text) {
    NSArray *parts = [text componentsSeparatedByString:@":"];
    if ([parts count] < 2 || [parts count] > 3) {
        return 0;
    }
    NSTimeInterval total = 0;
    for (NSString *part in parts) {
        NSString *digits = [part stringByTrimmingCharactersInSet:
            [NSCharacterSet whitespaceCharacterSet]];
        if ([digits length] == 0 ||
            [digits rangeOfCharacterFromSet:
                [[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location != NSNotFound) {
            return 0;
        }
        total = total * 60 + [digits integerValue];
    }
    return total;
}
@implementation YTVideoItem
- (NSTimeInterval)resumeAt {
    if (_resumeAt > 0) {
        return _resumeAt;
    }
    if (self.isLive || _watchedShare <= 0 || _watchedShare >= 0.95) {
        return 0;
    }
    NSTimeInterval length = YTSecondsInDuration(self.duration);
    if (length <= 0) {
        return 0;
    }
    return MAX(0.0, floor(length * _watchedShare) - 2.0);
}
- (id)init {
    self = [super init];
    if (self != nil) {
        _watchedShare = -1;
    }
    return self;
}
- (BOOL)isPlaylist {
    return [_playlistId length] > 0 && [_videoId length] == 0;
}
static BOOL YTMentionsLive(NSString *text) {
    return [text length] > 0
        && [text rangeOfString:@"LIVE"].location != NSNotFound;
}
static double YTWatchedShareIn(id renderer) {
    NSDictionary *resume = [YTJson findFirst:@"thumbnailOverlayResumePlaybackRenderer"
                                          in:renderer limit:600];
    if (resume == nil) {
        return -1;
    }
    NSInteger percent = [YTJson intIn:resume key:@"percentDurationWatched"];
    if (percent <= 0) {
        return -1;
    }
    return MIN(1.0, (double)percent / 100.0);
}
static NSTimeInterval YTResumeAtIn(id renderer) {
    NSArray *watches = [YTJson findAll:@"watchEndpoint" in:renderer limit:600];
    for (NSUInteger index = 0; index < [watches count]; index++) {
        NSInteger at = [YTJson intIn:[watches objectAtIndex:index]
                                 key:@"startTimeSeconds"];
        if (at > 0) {
            return (NSTimeInterval)at;
        }
    }
    return 0;
}
static BOOL YTRendererIsLive(id renderer, NSDictionary *badge) {
    if ([[YTJson textIn:badge key:@"style"] isEqualToString:@"LIVE"]) {
        return YES;
    }
    if (YTMentionsLive([YTJson textIn:[YTJson objectIn:badge key:@"icon"]
                                  key:@"iconType"])) {
        return YES;
    }
    NSArray *marks = [YTJson findAll:@"metadataBadgeRenderer"
                                  in:renderer limit:400];
    for (NSUInteger i = 0; i < [marks count]; i++) {
        if (YTMentionsLive([YTJson textIn:[marks objectAtIndex:i] key:@"style"])) {
            return YES;
        }
    }
    NSArray *models = [YTJson findAll:@"thumbnailBadgeViewModel"
                                   in:renderer limit:600];
    for (NSUInteger i = 0; i < [models count]; i++) {
        NSDictionary *model = [models objectAtIndex:i];
        if (YTMentionsLive([YTJson textIn:model key:@"badgeStyle"])
            || YTMentionsLive([YTJson findString:@"iconName" in:model limit:60])) {
            return YES;
        }
    }
    return NO;
}
- (NSString *)metadataLine {
    NSMutableArray *parts = [NSMutableArray array];
    if ([_channelTitle length] > 0) { [parts addObject:_channelTitle]; }
    if ([_viewCount length] > 0)    { [parts addObject:_viewCount]; }
    if ([_published length] > 0)    { [parts addObject:_published]; }
    return [parts componentsJoinedByString:@" • "];
}
+ (YTVideoItem *)fromTile:(NSDictionary *)tile {
    NSDictionary *onSelect = [YTJson objectIn:tile key:@"onSelectCommand"];
    NSDictionary *watch = [YTJson objectIn:onSelect key:@"watchEndpoint"];
    if (watch == nil) {
        watch = [YTJson objectIn:onSelect key:@"watchPlaylistEndpoint"];
    }
    NSString *videoId = [YTJson textIn:watch key:@"videoId"];
    if ([videoId length] != 11) {
        return nil;
    }
    YTVideoItem *item = [[YTVideoItem alloc] init];
    item.videoId = videoId;
    if ([YTJson findFirst:@"reelWatchEndpoint" in:tile limit:400] != nil) {
        item.isShort = YES;
    }
    NSString *playlistId = [YTJson textIn:watch key:@"playlistId"];
    if (playlistId != nil
        && ![playlistId hasPrefix:@"WL"] && ![playlistId hasPrefix:@"LL"]) {
        item.playlistId = playlistId;
    }
    NSDictionary *metadata = [YTJson objectIn:[YTJson objectIn:tile key:@"metadata"]
                                          key:@"tileMetadataRenderer"];
    item.title = [YTJson renderedText:metadata key:@"title"] ?: @"";
    NSArray *lines = [YTJson arrayIn:metadata key:@"lines"];
    if ([lines count] > 0) {
        item.channelTitle = YTTileLineText([YTJson objectAt:lines index:0], 0);
    }
    if ([lines count] > 1) {
        NSDictionary *second = [YTJson objectAt:lines index:1];
        item.published = YTTileLineText(second, -1);
        item.viewCount = YTTileLineText(second, -3);
    }
    NSDictionary *header = [YTJson objectIn:[YTJson objectIn:tile key:@"header"]
                                        key:@"tileHeaderRenderer"];
    NSDictionary *badge = [YTJson findFirst:@"thumbnailOverlayTimeStatusRenderer"
                                         in:header limit:400];
    item.duration = [YTJson renderedText:badge key:@"text"];
    if (YTRendererIsLive(tile, badge)) {
        item.isLive = YES;
    }
    item.watchedShare = YTWatchedShareIn(tile);
    item.resumeAt = YTResumeAtIn(tile);
    NSDictionary *browse = [YTJson findFirst:@"browseEndpoint" in:tile limit:400];
    NSString *browseId = [YTJson textIn:browse key:@"browseId"];
    if ([browseId hasPrefix:@"UC"]) {
        item.channelId = browseId;
    }
    item.thumbnail = [NSString stringWithFormat:
        @"https://i.ytimg.com/vi/%@/hqdefault.jpg", videoId];
    item.channelThumbnail =
        [YTJson thumbnailIn:tile key:@"channelThumbnailSupportedRenderers" minWidth:88];
    if (item.channelThumbnail == nil) {
        item.channelThumbnail = [YTJson thumbnailIn:tile key:@"channelThumbnail" minWidth:88];
    }
    return item;
}
+ (YTVideoItem *)fromRenderer:(NSDictionary *)renderer {
    if (![renderer isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSString *videoId = [YTJson textIn:renderer key:@"videoId"];
    if (videoId == nil) {
        videoId = [YTJson textIn:renderer key:@"contentId"];
    }
    if (videoId == nil) {
        NSDictionary *watch = [YTJson findFirst:@"watchEndpoint" in:renderer limit:400];
        videoId = [YTJson textIn:watch key:@"videoId"];
    }
    NSString *playlistId = nil;
    if ([videoId length] != 11) {
        NSString *candidate = [YTJson textIn:renderer key:@"playlistId"];
        if (candidate == nil) {
            NSDictionary *watch = [YTJson findFirst:@"watchEndpoint" in:renderer limit:400];
            candidate = [YTJson textIn:watch key:@"playlistId"];
        }
        if (candidate == nil) {
            candidate = videoId;
        }
        if ([candidate hasPrefix:@"VL"]) {
            candidate = [candidate substringFromIndex:2];
        }
        if (!YTLooksLikePlaylistId(candidate)) {
            return nil;
        }
        playlistId = candidate;
        videoId = nil;
    }
    YTVideoItem *item = [[YTVideoItem alloc] init];
    item.videoId = videoId;
    item.playlistId = playlistId;
    if ([YTJson findFirst:@"reelWatchEndpoint" in:renderer limit:400] != nil) {
        item.isShort = YES;
    }
    NSString *title = [YTJson renderedText:renderer key:@"title"];
    if (title == nil) { title = [YTJson renderedText:renderer key:@"headline"]; }
    if (title == nil) { title = [YTJson textIn:renderer key:@"title"]; }
    if (title == nil) {
        NSDictionary *meta = [YTJson findFirst:@"lockupMetadataViewModel" in:renderer limit:400];
        title = [YTJson renderedText:meta key:@"title"];
    }
    item.title = title ?: @"";
    NSString *channel = [YTJson renderedText:renderer key:@"longBylineText"];
    if (channel == nil) { channel = [YTJson renderedText:renderer key:@"shortBylineText"]; }
    if (channel == nil) { channel = [YTJson renderedText:renderer key:@"ownerText"]; }
    NSString *linked = nil;
    NSInteger authorRow = YTLockupAuthorRow(renderer, &linked);
    if (channel == nil && [linked length] > 0) {
        channel = linked;
    }
    item.channelTitle = channel;
    NSDictionary *browse = [YTJson findFirst:@"browseEndpoint" in:renderer limit:400];
    NSString *browseId = [YTJson textIn:browse key:@"browseId"];
    if ([browseId hasPrefix:@"UC"]) {
        item.channelId = browseId;
    }
    NSDictionary *decorated = [YTJson findFirst:@"decoratedAvatarViewModel"
                                             in:renderer limit:600];
    if (decorated != nil) {
        if (item.channelThumbnail == nil) {
            NSDictionary *avatar = [YTJson findFirst:@"avatarViewModel"
                                                  in:decorated limit:200];
            item.channelThumbnail = [YTJson thumbnailIn:
                [YTJson objectIn:avatar key:@"image"] key:@"sources" minWidth:88];
        }
        if ([item.channelId length] == 0) {
            NSDictionary *toChannel = [YTJson findFirst:@"browseEndpoint"
                                                     in:decorated limit:200];
            NSString *identifier = [YTJson textIn:toChannel key:@"browseId"];
            if ([identifier hasPrefix:@"UC"]) {
                item.channelId = identifier;
            }
        }
    }
    item.thumbnail = [YTJson thumbnailIn:renderer key:@"thumbnail" minWidth:480];
    if (item.thumbnail == nil) {
        item.thumbnail = YTLockupThumbnail(renderer, 480);
    }
    if (item.thumbnail == nil) {
        NSDictionary *image = [YTJson findFirst:@"image" in:renderer limit:400];
        item.thumbnail = [YTJson thumbnailIn:image key:@"sources" minWidth:480];
    }
    if (item.thumbnail == nil && videoId != nil) {
        item.thumbnail = [NSString stringWithFormat:
            @"https://i.ytimg.com/vi/%@/hqdefault.jpg", videoId];
    }
    item.channelThumbnail =
        [YTJson thumbnailIn:renderer key:@"channelThumbnailSupportedRenderers" minWidth:88];
    if (item.channelThumbnail == nil) {
        item.channelThumbnail = [YTJson thumbnailIn:renderer key:@"channelThumbnail" minWidth:88];
    }
    item.duration = [YTJson renderedText:renderer key:@"lengthText"];
    if (item.duration == nil) {
        item.duration = [YTJson renderedText:renderer key:@"thumbnailOverlayTimeStatusRenderer"];
    }
    NSDictionary *badge = [YTJson findFirst:@"thumbnailOverlayTimeStatusRenderer"
                                         in:renderer limit:400];
    if (YTRendererIsLive(renderer, badge)) {
        item.isLive = YES;
        item.duration = @"LIVE";
    }
    item.watchedShare = YTWatchedShareIn(renderer);
    item.resumeAt = YTResumeAtIn(renderer);
    if (item.duration == nil) {
        item.duration = [YTJson renderedText:badge key:@"text"];
    }
    if (item.duration == nil && playlistId == nil) {
        NSDictionary *overlay = [YTJson findFirst:@"thumbnailBadgeViewModel"
                                               in:renderer limit:600];
        item.duration = [YTJson textIn:overlay key:@"text"];
    }
    if ([item.duration length] == 0 && playlistId != nil) {
        NSDictionary *mark = [YTJson findFirst:@"thumbnailBadgeViewModel"
                                            in:renderer limit:600];
        item.duration = [YTJson textIn:mark key:@"text"];
        if (item.duration == nil) {
            NSDictionary *panel = [YTJson findFirst:@"thumbnailOverlayBottomPanelRenderer"
                                                 in:renderer limit:600];
            item.duration = [YTJson renderedText:panel key:@"text"];
        }
        if (item.duration == nil) {
            item.duration = [YTJson renderedText:renderer key:@"videoCountShortText"];
        }
        if (item.duration == nil) {
            item.duration = [YTJson renderedText:renderer key:@"videoCountText"];
        }
    }
    item.viewCount = [YTJson renderedText:renderer key:@"shortViewCountText"];
    if (item.viewCount == nil) {
        item.viewCount = [YTJson renderedText:renderer key:@"viewCountText"];
    }
    NSArray *textRows = YTLockupTextRows(renderer);
    NSInteger last = [textRows count] > 0
        ? (NSInteger)[[textRows lastObject] unsignedIntegerValue] : -1;
    if (last == authorRow) {
        last = -1;
        for (NSNumber *row in textRows) {
            if ((NSInteger)[row unsignedIntegerValue] < authorRow) {
                last = (NSInteger)[row unsignedIntegerValue];
            }
        }
    }
    if (last >= 0) {
        if (item.viewCount == nil) {
            item.viewCount = YTLockupMetadataPart(renderer, (NSUInteger)last, 0);
        }
    }
    item.published = [YTJson renderedText:renderer key:@"publishedTimeText"];
    if (item.published == nil && last >= 0) {
        item.published = YTLockupMetadataPart(renderer, (NSUInteger)last, 1);
    }
    return item;
}
+ (NSArray *)parseFrom:(id)tree {
    NSMutableArray *items = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSArray *found = [YTJson findAllOfAny:YTVideoRendererNames()
                                       in:tree
                                    limit:200000];
    for (NSDictionary *hit in found) {
        NSDictionary *node = [hit objectForKey:@"node"];
        YTVideoItem *item = [[hit objectForKey:@"name"] isEqualToString:@"tileRenderer"]
            ? [self fromTile:node]
            : [self fromRenderer:node];
        if (item == nil) {
            continue;
        }
        if (item.isShort && [YTSettings hidesShorts]) {
            continue;
        }
        NSString *key = [item.videoId length] > 0 ? item.videoId : item.playlistId;
        if (key == nil || [seen containsObject:key]) {
            continue;
        }
        [seen addObject:key];
        [items addObject:item];
    }
    return items;
}
+ (NSArray *)parseShortsFrom:(id)tree {
    NSMutableArray *items = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    NSArray *names = [NSArray arrayWithObjects:
        @"reelItemRenderer", @"shortsLockupViewModel", nil];
    NSArray *found = [YTJson findAllOfAny:names in:tree limit:200000];
    for (NSDictionary *hit in found) {
        NSDictionary *node = [hit objectForKey:@"node"];
        YTVideoItem *item = [self fromRenderer:node];
        if (item == nil) {
            item = [[YTVideoItem alloc] init];
        }
        NSDictionary *endpoint = [YTJson findFirst:@"reelWatchEndpoint"
                                                in:node limit:800];
        if ([item.videoId length] != 11) {
            item.videoId = [YTJson textIn:endpoint key:@"videoId"];
        }
        if ([item.videoId length] != 11) {
            continue;
        }
        item.shortsSequence = [YTJson textIn:endpoint key:@"sequenceParams"];
        if ([item.title length] == 0 || [item.viewCount length] == 0) {
            NSDictionary *overlay = [YTJson findFirst:@"overlayMetadata"
                                                   in:node limit:800];
            if ([item.title length] == 0) {
                item.title = [YTJson renderedText:overlay key:@"primaryText"];
            }
            if ([item.viewCount length] == 0) {
                item.viewCount = [YTJson renderedText:overlay key:@"secondaryText"];
            }
            if ([item.title length] == 0) {
                item.title = [YTJson renderedValue:
                    [YTJson findFirst:@"primaryText" in:node limit:800]];
            }
            if ([item.viewCount length] == 0) {
                item.viewCount = [YTJson renderedValue:
                    [YTJson findFirst:@"secondaryText" in:node limit:800]];
            }
        }
        if ([item.title length] == 0) {
            item.title = [YTJson renderedText:node key:@"headline"] ?: @"Shorts";
        }
        if ([item.thumbnail length] == 0) {
            item.thumbnail = [NSString stringWithFormat:
                @"https://i.ytimg.com/vi/%@/hqdefault.jpg", item.videoId];
        }
        if ([seen containsObject:item.videoId]) {
            continue;
        }
        item.isShort = YES;
        [seen addObject:item.videoId];
        [items addObject:item];
    }
    return items;
}
+ (NSArray *)parseChannelsFrom:(id)tree {
    NSMutableArray *items = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *node in [YTJson findAll:@"channelRenderer" in:tree limit:200000]) {
        NSString *channelId = [YTJson textIn:node key:@"channelId"];
        if ([channelId length] == 0 || [seen containsObject:channelId]) {
            continue;
        }
        [seen addObject:channelId];
        YTVideoItem *item = [[YTVideoItem alloc] init];
        item.channelId = channelId;
        item.title = [YTJson renderedText:node key:@"title"];
        item.thumbnail = [YTJson thumbnailIn:node key:@"thumbnail" minWidth:176];
        item.channelThumbnail = item.thumbnail;
        item.viewCount = [YTJson renderedText:node key:@"videoCountText"];
        item.channelTitle = [YTJson renderedText:node key:@"subscriberCountText"];
        item.published = [YTJson renderedText:node key:@"descriptionSnippet"];
        [items addObject:item];
    }
    return items;
}
@end
