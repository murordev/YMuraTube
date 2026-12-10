#import "YTTsMuxer.h"
#import "YTMp4.h"
static const uint16_t YTPidPat   = 0x0000;
static const uint16_t YTPidPmt   = 0x1000;
static const uint16_t YTPidVideo = 0x0100;
static const uint16_t YTPidAudio = 0x0101;
static const NSUInteger YTTsPacketSize = 188;
static const uint64_t YTMpegClock = 90000;
static const uint32_t YTAacRates[16] = {
    96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050,
    16000, 12000, 11025, 8000, 7350, 0, 0, 0
};
@implementation YTTsMuxer {
    NSMutableData *_output;
    YTTrackInit *_video;
    YTTrackInit *_audio;
    uint8_t _videoCounter;
    uint8_t _audioCounter;
    uint8_t _patCounter;
    uint8_t _pmtCounter;
    NSData *_parameterSets;
    BOOL _wroteTables;
}
- (id)initWithVideo:(YTTrackInit *)videoInit audio:(YTTrackInit *)audioInit {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _output = [NSMutableData data];
    _video = videoInit;
    _audio = audioInit;
    if (_video != nil) {
        _parameterSets = [self buildParameterSets];
    }
    return self;
}
#pragma mark Служебные таблицы
- (NSUInteger)writePacket:(const uint8_t *)payload
                   length:(NSUInteger)length
                      pid:(uint16_t)pid
                  counter:(uint8_t *)counter
                    start:(BOOL)start
                      pcr:(int64_t)pcr
             randomAccess:(BOOL)randomAccess {
    uint8_t packet[188];
    memset(packet, 0xFF, sizeof(packet));
    packet[0] = 0x47;                                        
    packet[1] = (uint8_t)((start ? 0x40 : 0x00) | ((pid >> 8) & 0x1F));
    packet[2] = (uint8_t)(pid & 0xFF);
    NSUInteger header = 4;
    NSUInteger adaptationLength = 0;
    BOOL needsPcr = (pcr >= 0);
    NSUInteger available = YTTsPacketSize - header;
    if (needsPcr) {
        adaptationLength = 8;   
    } else if (length < available) {
        adaptationLength = available - length;
        if (adaptationLength < 2) {
            adaptationLength = (adaptationLength == 1) ? 1 : 0;
        }
    }
    if (adaptationLength > 0) {
        packet[3] = (uint8_t)(0x30 | (*counter & 0x0F));     
        packet[4] = (uint8_t)(adaptationLength - 1);
        if (adaptationLength >= 2) {
            packet[5] = (uint8_t)((needsPcr ? 0x10 : 0x00) |
                                  (randomAccess ? 0x40 : 0x00));
            if (needsPcr) {
                uint64_t base = (uint64_t)pcr;
                packet[6] = (uint8_t)((base >> 25) & 0xFF);
                packet[7] = (uint8_t)((base >> 17) & 0xFF);
                packet[8] = (uint8_t)((base >> 9) & 0xFF);
                packet[9] = (uint8_t)((base >> 1) & 0xFF);
                packet[10] = (uint8_t)(((base & 0x01) << 7) | 0x7E);
                packet[11] = 0x00;
            }
            for (NSUInteger i = 6 + (needsPcr ? 6 : 0); i < 4 + adaptationLength; i++) {
                packet[i] = 0xFF;
            }
        }
        header += adaptationLength;
    } else {
        packet[3] = (uint8_t)(0x10 | (*counter & 0x0F));     
    }
    NSUInteger room = YTTsPacketSize - header;
    NSUInteger take = MIN(room, length);
    if (take > 0) {
        memcpy(packet + header, payload, take);
    }
    *counter = (uint8_t)((*counter + 1) & 0x0F);
    [_output appendBytes:packet length:YTTsPacketSize];
    return take;
}
- (void)writePayload:(NSData *)payload
                 pid:(uint16_t)pid
             counter:(uint8_t *)counter
                 pcr:(int64_t)pcr
        randomAccess:(BOOL)randomAccess {
    const uint8_t *bytes = [payload bytes];
    NSUInteger remaining = [payload length];
    BOOL start = YES;
    while (remaining > 0) {
        NSUInteger written = [self writePacket:bytes
                                        length:remaining
                                           pid:pid
                                       counter:counter
                                         start:start
                                           pcr:start ? pcr : -1
                                  randomAccess:start && randomAccess];
        bytes += written;
        remaining -= written;
        start = NO;
    }
}
static uint32_t YTCrc32(const uint8_t *bytes, NSUInteger length) {
    uint32_t crc = 0xFFFFFFFFu;
    for (NSUInteger i = 0; i < length; i++) {
        crc ^= (uint32_t)bytes[i] << 24;
        for (int bit = 0; bit < 8; bit++) {
            crc = (crc & 0x80000000u) ? ((crc << 1) ^ 0x04C11DB7u) : (crc << 1);
        }
    }
    return crc;
}
- (NSData *)wrapSection:(NSMutableData *)body tableId:(uint8_t)tableId {
    NSMutableData *section = [NSMutableData data];
    uint8_t header[3];
    NSUInteger sectionLength = [body length] + 4;
    header[0] = tableId;
    header[1] = (uint8_t)(0xB0 | ((sectionLength >> 8) & 0x0F));
    header[2] = (uint8_t)(sectionLength & 0xFF);
    [section appendBytes:header length:3];
    [section appendData:body];
    uint32_t crc = YTCrc32([section bytes], [section length]);
    uint8_t tail[4] = {
        (uint8_t)((crc >> 24) & 0xFF),
        (uint8_t)((crc >> 16) & 0xFF),
        (uint8_t)((crc >> 8) & 0xFF),
        (uint8_t)(crc & 0xFF)
    };
    [section appendBytes:tail length:4];
    NSMutableData *payload = [NSMutableData data];
    uint8_t pointer = 0;
    [payload appendBytes:&pointer length:1];
    [payload appendData:section];
    return payload;
}
- (void)writePat {
    NSMutableData *body = [NSMutableData data];
    uint8_t bytes[9] = {
        0x00, 0x01,             
        0xC1,                   
        0x00, 0x00,             
        0x00, 0x01,             
        (uint8_t)(0xE0 | ((YTPidPmt >> 8) & 0x1F)),
        (uint8_t)(YTPidPmt & 0xFF)
    };
    [body appendBytes:bytes length:sizeof(bytes)];
    [self writePayload:[self wrapSection:body tableId:0x00]
                   pid:YTPidPat
               counter:&_patCounter
                   pcr:-1
          randomAccess:NO];
}
- (void)writePmt {
    NSMutableData *body = [NSMutableData data];
    uint16_t pcrPid = (_video != nil) ? YTPidVideo : YTPidAudio;
    uint8_t head[7] = {
        0x00, 0x01,             
        0xC1,                   
        0x00, 0x00,             
        (uint8_t)(0xE0 | ((pcrPid >> 8) & 0x1F)),
        (uint8_t)(pcrPid & 0xFF)
    };
    [body appendBytes:head length:sizeof(head)];
    uint8_t infoLength[2] = { 0xF0, 0x00 };     
    [body appendBytes:infoLength length:2];
    if (_video != nil) {
        uint8_t entry[5] = {
            0x1B,
            (uint8_t)(0xE0 | ((YTPidVideo >> 8) & 0x1F)),
            (uint8_t)(YTPidVideo & 0xFF),
            0xF0, 0x00
        };
        [body appendBytes:entry length:sizeof(entry)];
    }
    if (_audio != nil) {
        uint8_t entry[5] = {
            0x0F,
            (uint8_t)(0xE0 | ((YTPidAudio >> 8) & 0x1F)),
            (uint8_t)(YTPidAudio & 0xFF),
            0xF0, 0x00
        };
        [body appendBytes:entry length:sizeof(entry)];
    }
    [self writePayload:[self wrapSection:body tableId:0x02]
                   pid:YTPidPmt
               counter:&_pmtCounter
                   pcr:-1
          randomAccess:NO];
}
- (void)ensureTables {
    if (_wroteTables) {
        return;
    }
    _wroteTables = YES;
    [self writePat];
    [self writePmt];
}
#pragma mark PES
static void YTWriteTimestamp(uint8_t *out, uint64_t value, uint8_t marker) {
    out[0] = (uint8_t)(marker | (((value >> 30) & 0x07) << 1) | 0x01);
    out[1] = (uint8_t)((value >> 22) & 0xFF);
    out[2] = (uint8_t)((((value >> 15) & 0x7F) << 1) | 0x01);
    out[3] = (uint8_t)((value >> 7) & 0xFF);
    out[4] = (uint8_t)(((value & 0x7F) << 1) | 0x01);
}
- (NSData *)buildPes:(NSData *)payload
           streamId:(uint8_t)streamId
                pts:(uint64_t)pts
                dts:(int64_t)dts {
    BOOL bothTimes = (dts >= 0 && (uint64_t)dts != pts);
    NSUInteger headerLength = bothTimes ? 10 : 5;
    NSMutableData *pes = [NSMutableData data];
    uint8_t head[9];
    head[0] = 0x00;
    head[1] = 0x00;
    head[2] = 0x01;
    head[3] = streamId;
    NSUInteger declared = [payload length] + 3 + headerLength;
    if (declared > 0xFFFF) {
        declared = 0;
    }
    head[4] = (uint8_t)((declared >> 8) & 0xFF);
    head[5] = (uint8_t)(declared & 0xFF);
    head[6] = 0x80;                                  
    head[7] = bothTimes ? 0xC0 : 0x80;               
    head[8] = (uint8_t)headerLength;
    [pes appendBytes:head length:sizeof(head)];
    uint8_t times[10];
    YTWriteTimestamp(times, pts, bothTimes ? 0x30 : 0x20);
    if (bothTimes) {
        YTWriteTimestamp(times + 5, (uint64_t)dts, 0x10);
    }
    [pes appendBytes:times length:headerLength];
    [pes appendData:payload];
    return pes;
}
#pragma mark Видео
- (NSData *)buildParameterSets {
    NSMutableData *sets = [NSMutableData data];
    uint8_t startCode[4] = { 0x00, 0x00, 0x00, 0x01 };
    for (NSData *sps in _video.sps) {
        if ([sps length] >= 4) {
            const uint8_t *bytes = [sps bytes];
            NSLog(@"[YouTube/Упаковка] H.264: разряд %u, уровень %u.%u",
                  bytes[1], bytes[3] / 10, bytes[3] % 10);
        }
        [sets appendBytes:startCode length:4];
        [sets appendData:sps];
    }
    for (NSData *pps in _video.pps) {
        [sets appendBytes:startCode length:4];
        [sets appendData:pps];
    }
    return sets;
}
- (NSData *)annexBFrom:(NSData *)sample {
    NSMutableData *out = [NSMutableData dataWithCapacity:[sample length] + 64];
    const uint8_t *bytes = [sample bytes];
    NSUInteger length = [sample length];
    NSUInteger cursor = 0;
    uint8_t lengthSize = _video.nalLengthSize;
    uint8_t startCode[4] = { 0x00, 0x00, 0x00, 0x01 };
    while (cursor + lengthSize <= length) {
        uint32_t naluLength = 0;
        for (uint8_t i = 0; i < lengthSize; i++) {
            naluLength = (naluLength << 8) | bytes[cursor + i];
        }
        cursor += lengthSize;
        if (naluLength == 0 || cursor + naluLength > length) {
            break;
        }
        [out appendBytes:startCode length:4];
        [out appendBytes:bytes + cursor length:naluLength];
        cursor += naluLength;
    }
    return out;
}
- (void)addVideoSample:(NSData *)sample
                   pts:(uint64_t)pts
                   dts:(uint64_t)dts
              keyframe:(BOOL)keyframe {
    if (_video == nil || [sample length] == 0) {
        return;
    }
    [self ensureTables];
    uint32_t scale = _video.timescale > 0 ? _video.timescale : 90000;
    uint64_t pts90 = pts * YTMpegClock / scale;
    uint64_t dts90 = dts * YTMpegClock / scale;
    NSMutableData *payload = [NSMutableData data];
    uint8_t aud[6] = { 0x00, 0x00, 0x00, 0x01, 0x09, 0xF0 };
    [payload appendBytes:aud length:sizeof(aud)];
    if (keyframe && _parameterSets != nil) {
        [payload appendData:_parameterSets];
    }
    [payload appendData:[self annexBFrom:sample]];
    NSData *pes = [self buildPes:payload streamId:0xE0 pts:pts90 dts:(int64_t)dts90];
    [self writePayload:pes
                   pid:YTPidVideo
               counter:&_videoCounter
                   pcr:keyframe ? (int64_t)dts90 : -1
          randomAccess:keyframe];
}
#pragma mark Звук
- (NSData *)adtsHeaderFor:(NSUInteger)frameLength {
    uint8_t header[7];
    NSUInteger total = frameLength + 7;
    uint8_t profile = _audio.audioObjectType > 0 ? _audio.audioObjectType : 2;
    uint8_t rateIndex = _audio.samplingFrequencyIndex & 0x0F;
    uint8_t channels = _audio.channelConfig > 0 ? _audio.channelConfig : 2;
    header[0] = 0xFF;
    header[1] = 0xF1;                                  
    header[2] = (uint8_t)(((profile - 1) << 6) | (rateIndex << 2) | ((channels >> 2) & 0x01));
    header[3] = (uint8_t)(((channels & 0x03) << 6) | ((total >> 11) & 0x03));
    header[4] = (uint8_t)((total >> 3) & 0xFF);
    header[5] = (uint8_t)(((total & 0x07) << 5) | 0x1F);
    header[6] = 0xFC;
    return [NSData dataWithBytes:header length:sizeof(header)];
}
- (void)addAudioSample:(NSData *)sample pts:(uint64_t)pts {
    if (_audio == nil || [sample length] == 0) {
        return;
    }
    [self ensureTables];
    uint32_t scale = _audio.timescale;
    if (scale == 0) {
        scale = YTAacRates[_audio.samplingFrequencyIndex & 0x0F];
    }
    if (scale == 0) {
        scale = 44100;
    }
    uint64_t pts90 = pts * YTMpegClock / scale;
    NSMutableData *payload = [NSMutableData data];
    [payload appendData:[self adtsHeaderFor:[sample length]]];
    [payload appendData:sample];
    NSData *pes = [self buildPes:payload streamId:0xC0 pts:pts90 dts:-1];
    [self writePayload:pes pid:YTPidAudio counter:&_audioCounter pcr:-1
              randomAccess:YES];
}
- (NSData *)finish {
    return _output;
}
@end
