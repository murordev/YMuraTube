#import "YTMusicApi.h"

#import "YTApi.h"
#import "YTAuth.h"
#import "YTHlsProxy.h"
#import "YTHttp.h"
#import "YTJson.h"
#import "YTMModels.h"
#import "YTPlayerJs.h"
#import "YTSabr.h"
#import "YTSettings.h"
#import "YTStreams.h"
#import "YTText.h"
#import "YTWebAuth.h"

static NSString *const YTMClientName = @"WEB_REMIX";
static NSString *const YTMClientNumber = @"67";
static NSString *const YTMClientVersion = @"1.20260430.01.00";
static NSString *const YTMUserAgent =
    @"Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) "
    @"Chrome/124.0.0.0 Safari/537.36";

static NSString *YTMSessionVisitorData = nil;

@implementation YTMusicApi

+ (NSString *)runsText:(id)obj {
    if (![obj isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    NSString *s = [YTJson textIn:obj key:@"simpleText"];
    if ([s length] > 0) {
        return YTSafeText(s);
    }
    NSArray *runs = [YTJson arrayIn:obj key:@"runs"];
    if ([runs count] == 0) {
        return nil;
    }
    NSMutableString *out = [NSMutableString string];
    for (NSDictionary *r in runs) {
        NSString *t = [YTJson textIn:r key:@"text"];
        if ([t length] > 0) {
            [out appendString:t];
        }
    }
    return [out length] > 0 ? YTSafeText(out) : nil;
}

+ (NSString *)bestThumb:(NSDictionary *)container {
    NSArray *thumbs = [YTJson arrayIn:container key:@"thumbnails"];
    if ([thumbs count] == 0) {
        return nil;
    }
    return [YTJson textIn:[thumbs lastObject] key:@"url"];
}

+ (NSDictionary *)post:(NSString *)endpoint
                  body:(NSDictionary *)body
           queryString:(NSString *)qs
                   ttl:(NSTimeInterval)ttl {
    NSMutableDictionary *payload = [NSMutableDictionary dictionaryWithDictionary:(body ?: @{})];

    NSMutableDictionary *client = [NSMutableDictionary dictionary];
    [client setObject:YTMClientName forKey:@"clientName"];
    [client setObject:YTMClientVersion forKey:@"clientVersion"];
    [client setObject:[YTApi hl] forKey:@"hl"];
    [client setObject:[YTApi gl] forKey:@"gl"];

    @synchronized ([YTMusicApi class]) {
        if ([YTMSessionVisitorData length] > 0) {
            [client setObject:YTMSessionVisitorData forKey:@"visitorData"];
        }
    }

    NSMutableDictionary *context = [NSMutableDictionary dictionaryWithObject:client forKey:@"client"];

    if ([YTWebAuth isSignedIn]) {
        NSString *page = [YTApi activeAccountPage];
        if ([page length] > 0) {
            [context setObject:[NSDictionary dictionaryWithObject:page forKey:@"onBehalfOfUser"]
                        forKey:@"user"];
        }
    }

    [payload setObject:context forKey:@"context"];

    NSString *url = [NSString stringWithFormat:
        @"https://music.youtube.com/youtubei/v1/%@?prettyPrint=false%@",
        endpoint, (qs ?: @"")];

    NSMutableURLRequest *req = YTRequest(url, NSURLRequestUseProtocolCachePolicy, 25.0);
    if (req == nil) {
        return nil;
    }

    [req setHTTPMethod:@"POST"];
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:YTMUserAgent forHTTPHeaderField:@"User-Agent"];
    [req setValue:YTMClientNumber forHTTPHeaderField:@"X-YouTube-Client-Name"];
    [req setValue:YTMClientVersion forHTTPHeaderField:@"X-YouTube-Client-Version"];
    [req setValue:@"https://music.youtube.com" forHTTPHeaderField:@"Origin"];
    [req setValue:@"https://music.youtube.com/" forHTTPHeaderField:@"Referer"];
    [req setValue:[NSString stringWithFormat:@"%@,%@;q=0.9", [YTApi hl], [YTApi hl]]
forHTTPHeaderField:@"Accept-Language"];

    BOOL signedIn = [YTWebAuth isSignedIn];
    if (signedIn) {
        NSString *sig = [YTWebAuth authorizationForOrigin:@"https://music.youtube.com"];
        if ([sig length] > 0) {
            [req setValue:sig forHTTPHeaderField:@"Authorization"];
            [req setValue:@"0" forHTTPHeaderField:@"X-Goog-AuthUser"];
            [req setValue:@"https://music.youtube.com" forHTTPHeaderField:@"X-Origin"];
        } else {
            signedIn = NO;
        }
    }

    [req setHTTPShouldHandleCookies:signedIn];

    NSError *err = nil;
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:payload options:0 error:&err];
    if (jsonData == nil) {
        return nil;
    }
    [req setHTTPBody:jsonData];

    YTHttpResponse *resp = [YTHttp send:req bodyLimit:(8 * 1024 * 1024) cacheForTTL:ttl];
    if (![resp isSuccessful] || [resp.body length] == 0) {
        NSLog(@"[YMuraTube/API] %@ HTTP %ld: %@", endpoint, (long)resp.statusCode, resp.error);
        return nil;
    }

    NSDictionary *json = [YTJson parse:resp.body];
    if (![json isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    NSString *vd = [YTJson textIn:[YTJson objectIn:json key:@"responseContext"] key:@"visitorData"];
    if ([vd length] > 0) {
        @synchronized ([YTMusicApi class]) {
            YTMSessionVisitorData = [vd copy];
        }
    }

    return json;
}

#pragma mark Разбор страниц YTM

+ (NSArray *)parseChipsIn:(NSDictionary *)cloud {
    NSArray *raw = [YTJson arrayIn:cloud key:@"chips"];
    if ([raw count] == 0) {
        return nil;
    }

    NSMutableArray *chips = [NSMutableArray arrayWithCapacity:[raw count]];
    for (NSDictionary *entry in raw) {
        NSDictionary *r = [YTJson objectIn:entry key:@"chipCloudChipRenderer"];
        if (r == nil) {
            continue;
        }
        YTMChip *chip = [[YTMChip alloc] init];
        chip.title = [self runsText:[YTJson objectIn:r key:@"text"]];
        chip.selected = [YTJson boolIn:r key:@"isSelected"];

        NSDictionary *nav = [YTJson objectIn:r key:@"navigationEndpoint"];
        NSDictionary *browse = [YTJson objectIn:nav key:@"browseEndpoint"];
        NSDictionary *search = [YTJson objectIn:nav key:@"searchEndpoint"];
        if (browse != nil) {
            chip.browseId = [YTJson textIn:browse key:@"browseId"];
            chip.params = [YTJson textIn:browse key:@"params"];
        } else if (search != nil) {
            chip.params = [YTJson textIn:search key:@"params"];
        }

        if ([chip.title length] > 0) {
            [chips addObject:chip];
        }
    }

    return chips;
}

+ (YTMShelf *)parseShelfNode:(NSDictionary *)node {
    if (![node isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    NSDictionary *carousel = [YTJson objectIn:node key:@"musicCarouselShelfRenderer"];
    if (carousel != nil) {
        NSDictionary *hdr = [YTJson objectIn:[YTJson objectIn:carousel key:@"header"]
                                         key:@"musicCarouselShelfBasicHeaderRenderer"];
        YTMShelf *shelf = [[YTMShelf alloc] init];
        shelf.title = [self runsText:[YTJson objectIn:hdr key:@"title"]];
        shelf.strapline = [self runsText:[YTJson objectIn:hdr key:@"strapline"]];

        NSDictionary *more = [YTJson objectIn:[YTJson objectIn:hdr key:@"moreContentButton"]
                                          key:@"buttonRenderer"];
        if (more != nil) {
            shelf.moreTitle = [self runsText:[YTJson objectIn:more key:@"text"]];
            NSDictionary *be = [YTJson objectIn:[YTJson objectIn:more key:@"navigationEndpoint"]
                                            key:@"browseEndpoint"];
            shelf.browseId = [YTJson textIn:be key:@"browseId"];
            shelf.params = [YTJson textIn:be key:@"params"];
        }

        NSArray *contents = [YTJson arrayIn:carousel key:@"contents"];
        NSMutableArray *items = [NSMutableArray array];
        BOOL hasListItems = NO;
        BOOL hasMoodButtons = NO;

        for (NSDictionary *c in contents) {
            NSDictionary *two = [YTJson objectIn:c key:@"musicTwoRowItemRenderer"];
            if (two != nil) {
                YTMItem *it = [YTMItem fromTwoRowRenderer:two];
                if (it != nil) { [items addObject:it]; }
                continue;
            }
            NSDictionary *resp = [YTJson objectIn:c key:@"musicResponsiveListItemRenderer"];
            if (resp != nil) {
                hasListItems = YES;
                YTMItem *it = [YTMItem fromResponsiveListItem:resp];
                if (it != nil) { [items addObject:it]; }
                continue;
            }
            NSDictionary *navBtn = [YTJson objectIn:c key:@"musicNavigationButtonRenderer"];
            if (navBtn != nil) {
                hasMoodButtons = YES;
                YTMItem *it = [YTMItem fromNavigationButton:navBtn];
                if (it != nil) { [items addObject:it]; }
            }
        }

        if ([items count] == 0) {
            return nil;
        }

        if (hasMoodButtons) {
            shelf.style = YTMShelfMoodGrid;
        } else if (hasListItems) {
            shelf.style = YTMShelfQuickPicks;
        } else {
            shelf.style = YTMShelfCarousel;
        }
        shelf.items = items;
        return shelf;
    }

    NSDictionary *listShelf = [YTJson objectIn:node key:@"musicShelfRenderer"];
    if (listShelf == nil) {
        listShelf = [YTJson objectIn:node key:@"musicPlaylistShelfRenderer"];
    }
    if (listShelf != nil) {
        YTMShelf *shelf = [[YTMShelf alloc] init];
        shelf.title = [self runsText:[YTJson objectIn:listShelf key:@"title"]];
        shelf.style = YTMShelfList;

        NSDictionary *bottom = [YTJson objectIn:[YTJson objectIn:listShelf key:@"bottomEndpoint"]
                                            key:@"browseEndpoint"];
        if (bottom != nil) {
            shelf.browseId = [YTJson textIn:bottom key:@"browseId"];
            shelf.params = [YTJson textIn:bottom key:@"params"];
            shelf.moreTitle = [self runsText:[YTJson objectIn:listShelf key:@"bottomText"]];
        }

        NSArray *contents = [YTJson arrayIn:listShelf key:@"contents"];
        NSMutableArray *items = [NSMutableArray array];
        for (NSDictionary *c in contents) {
            NSDictionary *resp = [YTJson objectIn:c key:@"musicResponsiveListItemRenderer"];
            if (resp != nil) {
                YTMItem *it = [YTMItem fromResponsiveListItem:resp];
                if (it != nil) { [items addObject:it]; }
            }
        }
        if ([items count] == 0) {
            return nil;
        }
        shelf.items = items;
        return shelf;
    }

    NSDictionary *cardShelf = [YTJson objectIn:node key:@"musicCardShelfRenderer"];
    if (cardShelf != nil) {
        YTMShelf *shelf = [[YTMShelf alloc] init];
        NSDictionary *hdr = [YTJson objectIn:[YTJson objectIn:cardShelf key:@"header"]
                                         key:@"musicCardShelfHeaderBasicRenderer"];
        shelf.title = [self runsText:[YTJson objectIn:hdr key:@"title"]];
        if ([shelf.title length] == 0) {
            shelf.title = @"Лучший результат";
        }
        shelf.style = YTMShelfList;

        NSMutableArray *items = [NSMutableArray array];

        // Главная карточка «Лучшего результата»
        YTMItem *top = [[YTMItem alloc] init];
        top.title = [self runsText:[YTJson objectIn:cardShelf key:@"title"]];
        top.subtitle = [self runsText:[YTJson objectIn:cardShelf key:@"subtitle"]];
        NSDictionary *tr = [YTJson objectIn:[YTJson objectIn:cardShelf key:@"thumbnail"]
                                        key:@"musicThumbnailRenderer"];
        top.thumbnail = [self bestThumb:[YTJson objectIn:tr key:@"thumbnail"]];
        NSDictionary *onTap = [YTJson objectIn:cardShelf key:@"onTap"];
        NSDictionary *watch = [YTJson objectIn:onTap key:@"watchEndpoint"];
        NSDictionary *browse = [YTJson objectIn:onTap key:@"browseEndpoint"];
        if (watch != nil) {
            top.videoId = [YTJson textIn:watch key:@"videoId"];
            top.playlistId = [YTJson textIn:watch key:@"playlistId"];
            top.kind = YTMItemSong;
        } else if (browse != nil) {
            top.browseId = [YTJson textIn:browse key:@"browseId"];
            top.params = [YTJson textIn:browse key:@"params"];
            NSDictionary *cfg = [YTJson objectIn:[YTJson objectIn:browse
                key:@"browseEndpointContextSupportedConfigs"]
                key:@"browseEndpointContextMusicConfig"];
            NSString *pt = [YTJson textIn:cfg key:@"pageType"];
            if ([pt isEqualToString:@"MUSIC_PAGE_TYPE_ARTIST"]) {
                top.kind = YTMItemArtist;
                top.isCircleThumbnail = YES;
            } else if ([pt isEqualToString:@"MUSIC_PAGE_TYPE_ALBUM"]) {
                top.kind = YTMItemAlbum;
            } else {
                top.kind = YTMItemPlaylist;
            }
        }
        if ([top.title length] > 0) {
            [items addObject:top];
        }

        NSArray *contents = [YTJson arrayIn:cardShelf key:@"contents"];
        for (NSDictionary *c in contents) {
            NSDictionary *resp = [YTJson objectIn:c key:@"musicResponsiveListItemRenderer"];
            if (resp != nil) {
                YTMItem *it = [YTMItem fromResponsiveListItem:resp];
                if (it != nil) { [items addObject:it]; }
            }
        }

        if ([items count] == 0) {
            return nil;
        }
        shelf.items = items;
        return shelf;
    }

    NSDictionary *grid = [YTJson objectIn:node key:@"gridRenderer"];
    if (grid != nil) {
        NSDictionary *hdr = [YTJson objectIn:[YTJson objectIn:grid key:@"header"]
                                         key:@"gridHeaderRenderer"];
        YTMShelf *shelf = [[YTMShelf alloc] init];
        shelf.title = [self runsText:[YTJson objectIn:hdr key:@"title"]];

        NSArray *raw = [YTJson arrayIn:grid key:@"items"];
        NSMutableArray *items = [NSMutableArray array];
        BOOL hasMoods = NO;

        for (NSDictionary *entry in raw) {
            NSDictionary *navBtn = [YTJson objectIn:entry key:@"musicNavigationButtonRenderer"];
            if (navBtn != nil) {
                hasMoods = YES;
                YTMItem *it = [YTMItem fromNavigationButton:navBtn];
                if (it != nil) { [items addObject:it]; }
                continue;
            }
            NSDictionary *two = [YTJson objectIn:entry key:@"musicTwoRowItemRenderer"];
            if (two != nil) {
                YTMItem *it = [YTMItem fromTwoRowRenderer:two];
                if (it != nil) { [items addObject:it]; }
            }
        }

        if ([items count] == 0) {
            return nil;
        }

        if (hasMoods) {
            shelf.style = ([items count] <= 6 && [shelf.title length] == 0)
                ? YTMShelfNavButtons : YTMShelfMoodGrid;
        } else {
            shelf.style = YTMShelfCarousel;
        }
        shelf.items = items;
        return shelf;
    }

    return nil;
}

+ (YTMPage *)parsePageFromResponse:(NSDictionary *)json browseId:(NSString *)browseId {
    if (![json isKindOfClass:[NSDictionary class]]) {
        return nil;
    }

    YTMPage *page = [[YTMPage alloc] init];
    page.browseId = browseId;

    // Заголовок страницы (для альбома, плейлиста, артиста, чартов)
    NSDictionary *header = [YTJson objectIn:json key:@"header"];
    NSDictionary *immHdr = [YTJson objectIn:header key:@"musicImmersiveHeaderRenderer"];
    NSDictionary *detHdr = [YTJson objectIn:header key:@"musicDetailHeaderRenderer"];
    NSDictionary *respHdr = [YTJson objectIn:header key:@"musicResponsiveHeaderRenderer"];
    NSDictionary *musHdr = [YTJson objectIn:header key:@"musicHeaderRenderer"];

    if (immHdr != nil) {
        page.isArtistHeader = YES;
        page.title = [self runsText:[YTJson objectIn:immHdr key:@"title"]];
        page.pageDescription = [self runsText:[YTJson objectIn:immHdr key:@"description"]];
        NSDictionary *tr = [YTJson objectIn:[YTJson objectIn:immHdr key:@"thumbnail"]
                                        key:@"musicThumbnailRenderer"];
        page.headerImageUrl = [self bestThumb:[YTJson objectIn:tr key:@"thumbnail"]];
        NSDictionary *playBtn = [YTJson objectIn:[YTJson objectIn:immHdr key:@"playButton"]
                                             key:@"buttonRenderer"];
        NSDictionary *we = [YTJson objectIn:[YTJson objectIn:playBtn key:@"navigationEndpoint"]
                                        key:@"watchEndpoint"];
        page.playAllVideoId = [YTJson textIn:we key:@"videoId"];
        page.playAllPlaylistId = [YTJson textIn:we key:@"playlistId"];
    } else if (detHdr != nil) {
        page.title = [self runsText:[YTJson objectIn:detHdr key:@"title"]];
        page.subtitle = [self runsText:[YTJson objectIn:detHdr key:@"subtitle"]];
        page.secondSubtitle = [self runsText:[YTJson objectIn:detHdr key:@"secondSubtitle"]];
        page.pageDescription = [self runsText:[YTJson objectIn:detHdr key:@"description"]];
        NSDictionary *tr = [YTJson objectIn:[YTJson objectIn:detHdr key:@"thumbnail"]
                                        key:@"musicThumbnailRenderer"];
        page.headerImageUrl = [self bestThumb:[YTJson objectIn:tr key:@"thumbnail"]];
    } else if (musHdr != nil) {
        page.title = [self runsText:[YTJson objectIn:musHdr key:@"title"]];
    }

    // Если заголовок (musicResponsiveHeaderRenderer) приехал внутри twoColumnBrowseResultsRenderer
    if (respHdr == nil) {
        respHdr = [YTJson findFirst:@"musicResponsiveHeaderRenderer" in:json limit:2000];
    }
    if (respHdr != nil && [page.title length] == 0) {
        page.title = [self runsText:[YTJson objectIn:respHdr key:@"title"]];
        page.subtitle = [self runsText:[YTJson objectIn:respHdr key:@"subtitle"]];
        page.secondSubtitle = [self runsText:[YTJson objectIn:respHdr key:@"secondSubtitle"]];
        NSDictionary *strap = [YTJson objectIn:respHdr key:@"straplineTextOne"];
        if (strap != nil && [page.subtitle length] > 0) {
            NSString *artist = [self runsText:strap];
            if ([artist length] > 0) {
                page.subtitle = [NSString stringWithFormat:@"%@ • %@", artist, page.subtitle];
            }
        }
        NSDictionary *tr = [YTJson objectIn:[YTJson objectIn:respHdr key:@"thumbnail"]
                                        key:@"musicThumbnailRenderer"];
        page.headerImageUrl = [self bestThumb:[YTJson objectIn:tr key:@"thumbnail"]];
    }

    // Ищем sectionListRenderer / sectionListContinuation
    NSDictionary *sectionList = [YTJson findFirst:@"sectionListRenderer" in:json limit:3000];
    if (sectionList == nil) {
        sectionList = [YTJson findFirst:@"sectionListContinuation" in:json limit:3000];
    }

    if (sectionList != nil) {
        NSDictionary *hdrCloud = [YTJson objectIn:[YTJson objectIn:sectionList key:@"header"]
                                              key:@"chipCloudRenderer"];
        if (hdrCloud != nil) {
            page.chips = [self parseChipsIn:hdrCloud];
        }

        NSArray *conts = [YTJson arrayIn:sectionList key:@"continuations"];
        for (NSDictionary *c in conts) {
            NSDictionary *nc = [YTJson objectIn:c key:@"nextContinuationData"];
            NSString *tok = [YTJson textIn:nc key:@"continuation"];
            if ([tok length] > 0) {
                page.continuation = tok;
                break;
            }
        }
    }

    // Вторичные страницы (альбом/плейлист на WEB_REMIX часто в twoColumnBrowseResultsRenderer)
    NSArray *rawSections = [YTJson arrayIn:sectionList key:@"contents"];
    NSMutableArray *shelves = [NSMutableArray array];
    NSMutableArray *looseListItems = [NSMutableArray array];

    for (NSDictionary *sec in rawSections) {
        NSDictionary *itemSec = [YTJson objectIn:sec key:@"itemSectionRenderer"];
        if (itemSec != nil) {
            NSArray *ic = [YTJson arrayIn:itemSec key:@"contents"];
            for (NSDictionary *entry in ic) {
                NSDictionary *resp = [YTJson objectIn:entry key:@"musicResponsiveListItemRenderer"];
                if (resp != nil) {
                    YTMItem *it = [YTMItem fromResponsiveListItem:resp];
                    if (it != nil) { [looseListItems addObject:it]; }
                } else {
                    YTMShelf *nested = [self parseShelfNode:entry];
                    if (nested != nil) { [shelves addObject:nested]; }
                }
            }
            continue;
        }

        if ([looseListItems count] > 0) {
            YTMShelf *merged = [[YTMShelf alloc] init];
            merged.style = YTMShelfList;
            merged.items = [looseListItems copy];
            [shelves addObject:merged];
            [looseListItems removeAllObjects];
        }

        YTMShelf *shelf = [self parseShelfNode:sec];
        if (shelf != nil) {
            [shelves addObject:shelf];
        }
    }

    if ([looseListItems count] > 0) {
        YTMShelf *merged = [[YTMShelf alloc] init];
        merged.style = YTMShelfList;
        merged.items = [looseListItems copy];
        [shelves addObject:merged];
    }

    // Для twoColumnBrowseResultsRenderer (альбом / плейлист): треки лежат в secondaryContents
    NSDictionary *twoCol = [YTJson findFirst:@"twoColumnBrowseResultsRenderer" in:json limit:500];
    if (twoCol != nil) {
        NSDictionary *secContent = [YTJson objectIn:twoCol key:@"secondaryContents"];
        NSDictionary *secList = [YTJson findFirst:@"sectionListRenderer" in:secContent limit:1500];
        for (NSDictionary *node in [YTJson arrayIn:secList key:@"contents"]) {
            YTMShelf *s = [self parseShelfNode:node];
            if (s != nil) {
                [shelves addObject:s];
            }
        }
    }

    // Если плейлист/альбом, запоминаем первый playable трек + playlistId
    if ([page.playAllVideoId length] == 0) {
        for (YTMShelf *s in shelves) {
            for (YTMItem *it in s.items) {
                if ([it.videoId length] > 0) {
                    page.playAllVideoId = it.videoId;
                    if ([page.playAllPlaylistId length] == 0) {
                        page.playAllPlaylistId = it.playlistId;
                    }
                    break;
                }
            }
            if ([page.playAllVideoId length] > 0) {
                break;
            }
        }
    }

    // Для списков внутри альбома у элементов может не быть индивидуальной картинки — подставим обложку альбома
    if ([page.headerImageUrl length] > 0) {
        for (YTMShelf *s in shelves) {
            for (YTMItem *it in s.items) {
                if ([it.thumbnail length] == 0 && it.kind == YTMItemSong) {
                    it.thumbnail = page.headerImageUrl;
                }
                if ([it.artistName length] == 0 && [page.title length] > 0 && page.isArtistHeader) {
                    it.artistName = page.title;
                }
            }
        }
    }

    page.shelves = shelves;
    return page;
}

#pragma mark Публичные методы API

+ (YTMPage *)homeWithParams:(NSString *)params {
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObject:@"FEmusic_home"
                                                                   forKey:@"browseId"];
    if ([params length] > 0) {
        [body setObject:params forKey:@"params"];
    }
    NSDictionary *json = [self post:@"browse" body:body queryString:nil ttl:120];
    return [self parsePageFromResponse:json browseId:@"FEmusic_home"];
}

+ (YTMPage *)homeContinuation:(NSString *)continuation {
    if ([continuation length] == 0) {
        return nil;
    }
    NSString *esc = (NSString *)CFBridgingRelease(CFURLCreateStringByAddingPercentEscapes(
        kCFAllocatorDefault, (__bridge CFStringRef)continuation, NULL,
        CFSTR(":/?#[]@!$&'()*+,;="), kCFStringEncodingUTF8));
    NSString *qs = [NSString stringWithFormat:@"&ctoken=%@&continuation=%@&type=next",
                    esc ?: continuation, esc ?: continuation];
    NSDictionary *json = [self post:@"browse" body:@{} queryString:qs ttl:120];
    return [self parsePageFromResponse:json browseId:@"FEmusic_home"];
}

+ (YTMPage *)explore {
    NSDictionary *json = [self post:@"browse"
                               body:@{@"browseId": @"FEmusic_explore"}
                        queryString:nil
                                ttl:180];
    return [self parsePageFromResponse:json browseId:@"FEmusic_explore"];
}

+ (YTMPage *)browse:(NSString *)browseId params:(NSString *)params {
    if ([browseId length] == 0) {
        return nil;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObject:browseId
                                                                   forKey:@"browseId"];
    if ([params length] > 0) {
        [body setObject:params forKey:@"params"];
    }
    NSDictionary *json = [self post:@"browse" body:body queryString:nil ttl:120];
    YTMPage *page = [self parsePageFromResponse:json browseId:browseId];

    NSMutableArray *counts = [NSMutableArray array];
    for (YTMShelf *shelf in page.shelves) {
        [counts addObject:[NSNumber numberWithUnsignedInteger:[shelf.items count]]];
    }

    BOOL guest = [YTJson findFirst:@"messageRenderer" in:json limit:4000] != nil;

    NSLog(@"[YMuraTube/API] browse %@ (signedIn=%d) keys=%@ полок=%lu элементы=%@ "
          @"гостевая плашка=%@",
          browseId, [YTWebAuth isSignedIn], [json allKeys],
          (unsigned long)[page.shelves count], counts,
          guest ? @"да" : @"нет");

    return page;
}

+ (YTMPage *)libraryLanding {
    if (![YTWebAuth isSignedIn]) {
        return nil;
    }
    NSDictionary *json = [self post:@"browse"
                               body:@{@"browseId": @"FEmusic_library_landing"}
                        queryString:nil
                                ttl:60];
    return [self parsePageFromResponse:json browseId:@"FEmusic_library_landing"];
}

+ (YTMPage *)search:(NSString *)query params:(NSString *)params {
    if ([query length] == 0) {
        return nil;
    }
    NSMutableDictionary *body = [NSMutableDictionary dictionaryWithObject:query forKey:@"query"];
    if ([params length] > 0) {
        [body setObject:params forKey:@"params"];
    }
    NSDictionary *json = [self post:@"search" body:body queryString:nil ttl:60];
    YTMPage *page = [self parsePageFromResponse:json browseId:nil];
    page.title = query;
    return page;
}

+ (NSArray *)searchSuggestions:(NSString *)query {
    if ([query length] == 0) {
        return @[];
    }
    NSDictionary *json = [self post:@"music/get_search_suggestions"
                               body:@{@"input": query}
                        queryString:nil
                                ttl:30];
    if (json == nil) {
        return @[];
    }
    NSArray *renderers = [YTJson findAll:@"searchSuggestionRenderer" in:json limit:800];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *r in renderers) {
        NSString *t = [self runsText:[YTJson objectIn:r key:@"suggestion"]];
        if ([t length] > 0) {
            [out addObject:t];
        }
    }
    return out;
}

+ (NSDictionary *)queueForVideo:(NSString *)videoId playlist:(NSString *)playlistId {
    if ([videoId length] == 0 && [playlistId length] == 0) {
        return nil;
    }

    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    [body setObject:[NSNumber numberWithBool:YES] forKey:@"isAudioOnly"];
    [body setObject:[NSNumber numberWithBool:YES] forKey:@"enablePersistentPlaylistPanel"];
    if ([videoId length] > 0) {
        [body setObject:videoId forKey:@"videoId"];
    }
    if ([playlistId length] > 0) {
        [body setObject:playlistId forKey:@"playlistId"];
    } else if ([videoId length] > 0) {
        // RDAMVM<videoId> — авто-микс YouTube Music для одиночного трека!
        [body setObject:[@"RDAMVM" stringByAppendingString:videoId] forKey:@"playlistId"];
    }

    NSDictionary *json = [self post:@"next" body:body queryString:nil ttl:0];
    if (json == nil) {
        return nil;
    }

    NSMutableDictionary *out = [NSMutableDictionary dictionary];

    // Вкладки «Далее», «Текст», «Похожие»
    NSArray *tabs = [YTJson findAll:@"tabRenderer" in:json limit:1200];
    for (NSDictionary *tr in tabs) {
        NSDictionary *be = [YTJson objectIn:[YTJson objectIn:tr key:@"endpoint"] key:@"browseEndpoint"];
        NSString *bid = [YTJson textIn:be key:@"browseId"];
        NSDictionary *cfg = [YTJson objectIn:[YTJson objectIn:be
            key:@"browseEndpointContextSupportedConfigs"]
            key:@"browseEndpointContextMusicConfig"];
        NSString *pt = [YTJson textIn:cfg key:@"pageType"];
        if ([pt isEqualToString:@"MUSIC_PAGE_TYPE_TRACK_LYRICS"] && [bid length] > 0) {
            [out setObject:bid forKey:@"lyricsBrowseId"];
        } else if ([pt isEqualToString:@"MUSIC_PAGE_TYPE_TRACK_RELATED"] && [bid length] > 0) {
            [out setObject:bid forKey:@"relatedBrowseId"];
        }
    }

    // Очередь треков
    NSDictionary *panel = [YTJson findFirst:@"playlistPanelRenderer" in:json limit:4000];
    NSArray *contents = [YTJson arrayIn:panel key:@"contents"];
    NSMutableArray *items = [NSMutableArray array];
    NSInteger currentIdx = 0;

    for (NSDictionary *entry in contents) {
        NSDictionary *pv = [YTJson objectIn:entry key:@"playlistPanelVideoRenderer"];
        if (pv != nil) {
            YTMItem *it = [YTMItem fromPlaylistPanelVideo:pv];
            if (it != nil) {
                if ([YTJson boolIn:pv key:@"selected"]) {
                    currentIdx = (NSInteger)[items count];
                }
                [items addObject:it];
            }
            continue;
        }
        NSDictionary *am = [YTJson objectIn:entry key:@"automixPreviewVideoRenderer"];
        if (am != nil) {
            NSDictionary *we = [YTJson findFirst:@"watchPlaylistEndpoint" in:am limit:100];
            NSString *apid = [YTJson textIn:we key:@"playlistId"];
            if ([apid length] > 0) {
                [out setObject:apid forKey:@"automixPlaylistId"];
            }
        }
    }

    [out setObject:items forKey:@"items"];
    [out setObject:[NSNumber numberWithInteger:currentIdx] forKey:@"currentIndex"];

    NSString *qTitle = [self runsText:[YTJson objectIn:panel key:@"title"]];
    if ([qTitle length] > 0) {
        [out setObject:qTitle forKey:@"title"];
    }

    // Текущее состояние лайка/дизлайка трека (playerOverlays лежит на верхнем уровне)
    NSDictionary *overlays = [YTJson objectIn:json key:@"playerOverlays"];
    NSDictionary *likeBtn = [YTJson findFirst:@"likeButtonRenderer"
                                           in:(overlays ?: json)
                                        limit:800];
    if (likeBtn != nil) {
        NSString *status = [YTJson textIn:likeBtn key:@"likeStatus"];
        NSLog(@"[YMuraTube/Оценка] Текущий статус %@: %@", videoId, status ?: @"nil");
        if ([status isEqualToString:@"LIKE"]) {
            [out setObject:@"like" forKey:@"rating"];
        } else if ([status isEqualToString:@"DISLIKE"]) {
            [out setObject:@"dislike" forKey:@"rating"];
        } else if ([status length] > 0) {
            [out setObject:@"none" forKey:@"rating"];
        }
    }

    return out;
}

+ (NSDictionary *)lyricsForBrowseId:(NSString *)browseId {
    if ([browseId length] == 0) {
        return nil;
    }
    NSDictionary *json = [self post:@"browse"
                               body:@{@"browseId": browseId}
                        queryString:nil
                                ttl:300];
    NSDictionary *desc = [YTJson findFirst:@"musicDescriptionShelfRenderer" in:json limit:2000];
    if (desc == nil) {
        return nil;
    }

    NSString *text = [self runsText:[YTJson objectIn:desc key:@"description"]];
    NSString *footer = [self runsText:[YTJson objectIn:desc key:@"footer"]];
    if ([text length] == 0) {
        return nil;
    }

    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    [out setObject:text forKey:@"text"];
    if ([footer length] > 0) {
        [out setObject:footer forKey:@"footer"];
    }
    return out;
}

+ (YTMPage *)relatedForBrowseId:(NSString *)browseId {
    return [self browse:browseId params:nil];
}

#pragma mark Воспроизведение аудио

+ (NSString *)resolveStreamForVideo:(NSString *)videoId
                          maxHeight:(NSInteger)maxHeight
                     playerResponse:(NSDictionary **)outResponse
                            botGate:(BOOL *)outBotGate {
    if ([videoId length] == 0) {
        return nil;
    }

    NSDictionary *player = [YTApi playerResponse:videoId];
    if (outResponse != NULL) {
        *outResponse = player;
    }

    if ([YTApi isBotGate:player]) {
        if (outBotGate != NULL) {
            *outBotGate = YES;
        }
        return nil;
    }

    NSArray *formats = [YTStreams formatsFrom:player];

    // 1. Подача SABR (если нет готовых адресов или включён SABR)
    if ([formats count] == 0 &&
        [YTJson textIn:[YTJson objectIn:player key:@"streamingData"]
                   key:@"serverAbrStreamingUrl"] != nil) {
        YTSabr *sabr = [YTStreams sabrFor:player maxHeight:maxHeight audioTrack:nil exact:NO];
        if (sabr != nil) {
            NSString *local = [[YTHlsProxy shared] openWithSabr:sabr];
            if ([local length] > 0) {
                return local;
            }
        }
        [YTPlayerJs forgetPlayerId];
        NSDictionary *plain = [YTApi androidVrPlayerResponse:videoId];
        NSArray *plainFormats = [YTStreams formatsFrom:plain];
        if ([plainFormats count] > 0) {
            player = plain;
            formats = plainFormats;
            if (outResponse != NULL) {
                *outResponse = player;
            }
        }
    }

    // 2. Раздельные дорожки DASH -> перекладка в MPEG-TS/HLS через YTHlsProxy
    if ([formats count] > 0) {
        YTFormat *video = [YTStreams chooseVideo:formats maxHeight:maxHeight];
        YTFormat *audio = [YTStreams chooseAudio:formats preferredTrack:nil];
        if (video != nil && audio != nil) {
            NSString *local = [[YTHlsProxy shared] openWithVideo:video audio:audio];
            if ([local length] > 0) {
                return local;
            }
        }
    }

    // 3. Склеенный поток (itag 18) через локальный ретранслятор
    NSString *progressive = [YTStreams progressiveUrlIn:player];
    if ([progressive length] > 0) {
        NSString *local = [[YTHlsProxy shared] relayUrl:progressive
                                               duration:[YTStreams lengthIn:player]];
        if ([local length] > 0) {
            return local;
        }
    }

    // 4. Готовый HLS-манифест (IOS-клиент)
    NSString *manifest = [YTJson textIn:[YTJson objectIn:player key:@"streamingData"]
                                    key:@"hlsManifestUrl"];
    if ([manifest length] > 0) {
        return manifest;
    }

    return nil;
}

+ (BOOL)rateTrack:(NSString *)videoId as:(NSString *)action {
    if ([videoId length] == 0) {
        return NO;
    }

    NSString *endpoint = @"like/removelike";
    if ([action isEqualToString:@"like"]) {
        endpoint = @"like/like";
    } else if ([action isEqualToString:@"dislike"]) {
        endpoint = @"like/dislike";
    }

    if ([YTWebAuth isSignedIn]) {
        NSDictionary *body = @{@"target": @{@"videoId": videoId}};
        NSDictionary *json = [self post:endpoint body:body queryString:nil ttl:0];
        if (json != nil && [YTJson objectIn:json key:@"error"] == nil) {
            NSLog(@"[YMuraTube/Оценка] %@ для %@: принята (WEB_REMIX, keys=%@)",
                  endpoint, videoId, [json allKeys]);
            return YES;
        }
        NSLog(@"[YMuraTube/Оценка] %@ для %@: отказ WEB_REMIX (%@)",
              endpoint, videoId, [YTJson objectIn:json key:@"error"]);
    }

    return [YTApi rate:videoId as:action params:nil];
}

@end
