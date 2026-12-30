//
//  Features.mm
//  FFExternalPatch
//
//  Cada función tiene un id igual al del panel (FF External/Models/PanelFunction.swift).
//  Los parches van en FFExternalOffsets.json, que se puede cambiar sin recompilar:
//
//  {
//    "version": "1.0",
//    "patches": {
//      "hs-peito": { "offset": 123456, "on": "01000000", "off": "00000000" }
//    }
//  }
//
//  "offset" es relativo a la base de la imagen principal del juego
//  (la del ejecutable de Free Fire) y "on"/"off" son los bytes que se escriben.
//

#import "Features.h"
#import "Bridge.h"
#import "Overlay.h"

#import <mach/mach.h>
#import <mach-o/dyld.h>
#import <libkern/OSCacheControl.h>
#import <sys/mman.h>
#import <string.h>

@implementation FEFeatures {
    NSArray<NSDictionary *> *_catalog;
    NSMutableDictionary<NSString *, NSDictionary *> *_patches;
    NSMutableSet<NSString *> *_active;
}

+ (instancetype)shared {
    static FEFeatures *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[FEFeatures alloc] init];
    });
    return shared;
}

- (instancetype)init {
    if ((self = [super init])) {
        _active = [NSMutableSet set];
        _patches = [NSMutableDictionary dictionary];
        _catalog = @[
            @{@"id": @"bala-magica-antena", @"title": @"BALA MAGICA + ANTENA DEDO ESQUERDO", @"short": @"BALA MAGICA"},
            @{@"id": @"hs-alto-tornozelo", @"title": @"HS ALTO + ANTENA TORNOZELO", @"short": @"HS ALTO"},
            @{@"id": @"hs-peito", @"title": @"HS PEITO", @"short": @"HS PEITO"},
            @{@"id": @"hs-peito-antena", @"title": @"HS PEITO + ANTENA", @"short": @"HS PEITO + ANTENA"},
            @{@"id": @"hs-peito-antena-v2", @"title": @"HS PEITO + ANTENA V2", @"short": @"HS PEITO + ANTENA V2"},
            @{@"id": @"hs-peito-v2", @"title": @"HS PEITO V2", @"short": @"HS PEITO V2"},
            @{@"id": @"hs-pescoco", @"title": @"HS PESCOÇO", @"short": @"HS PESCOÇO"},
            @{@"id": @"hs-pescoco-antena", @"title": @"HS PESCOÇO + ANTENA", @"short": @"HS PESCOÇO + ANTENA"},
            @{@"id": @"auto-headshot", @"title": @"AUTO HEADSHOT", @"short": @"AUTO HEADSHOT"},
            @{@"id": @"aimbot-suave", @"title": @"AIMBOT SUAVE", @"short": @"AIMBOT"},
            @{@"id": @"esp-box", @"title": @"ESP BOX", @"short": @"ESP BOX"},
            @{@"id": @"mira-magnetica", @"title": @"MIRA MAGNETICA", @"short": @"MIRA MAGNETICA"},
            @{@"id": @"antena-aerea", @"title": @"ANTENA AEREA", @"short": @"ANTENA AEREA"},
            @{@"id": @"bala-magica-v2", @"title": @"BALA MAGICA V2", @"short": @"BALA MAGICA V2"},
            @{@"id": @"troca-rapida", @"title": @"TROCA RAPIDA", @"short": @"TROCA RAPIDA"},
            @{@"id": @"sincronizar", @"title": @"SINCRONIZAR", @"short": @"SINCRONIZAR"},
        ];
    }
    return self;
}

- (BOOL)knowsIdentifier:(NSString *)identifier {
    for (NSDictionary *entry in _catalog) {
        if ([entry[@"id"] isEqualToString:identifier]) return YES;
    }
    return NO;
}

#pragma mark - Offsets

- (void)loadOffsets {
    NSString *path = [[NSBundle mainBundle] pathForResource:@"FFExternalOffsets" ofType:@"json"];
    if (!path) return;

    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return;

    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![root isKindOfClass:[NSDictionary class]]) return;

    NSDictionary *patches = root[@"patches"];
    if (![patches isKindOfClass:[NSDictionary class]]) return;

    @synchronized (_patches) {
        [_patches removeAllObjects];
        for (NSString *identifier in patches) {
            NSDictionary *entry = patches[identifier];
            if (![entry isKindOfClass:[NSDictionary class]]) continue;
            NSData *onBytes = [self dataFromHex:entry[@"on"]];
            NSData *offBytes = [self dataFromHex:entry[@"off"]];
            NSNumber *offset = entry[@"offset"];
            if (!offset || !onBytes || !offBytes) continue;
            _patches[identifier] = @{@"offset": offset, @"on": onBytes, @"off": offBytes};
        }
    }
}

- (nullable NSData *)dataFromHex:(id)value {
    if (![value isKindOfClass:[NSString class]]) return nil;
    NSString *hex = [(NSString *)value stringByReplacingOccurrencesOfString:@" " withString:@""];
    if (hex.length == 0 || hex.length % 2 != 0) return nil;

    NSMutableData *data = [NSMutableData dataWithLength:hex.length / 2];
    uint8_t *bytes = (uint8_t *)data.mutableBytes;
    for (NSUInteger i = 0; i < hex.length / 2; i++) {
        unsigned int byte = 0;
        NSScanner *scanner = [NSScanner scannerWithString:[hex substringWithRange:NSMakeRange(i * 2, 2)]];
        if (![scanner scanHexInt:&byte]) return nil;
        bytes[i] = (uint8_t)byte;
    }
    return data;
}

- (void)writeBytes:(NSData *)bytes atOffset:(uint64_t)offset {
    uintptr_t base = (uintptr_t)_dyld_get_image_header(0);
    if (base == 0) return;

    uintptr_t address = base + (uintptr_t)offset;
    uintptr_t pageSize = (uintptr_t)getpagesize();
    uintptr_t pageStart = address & ~(pageSize - 1);
    uintptr_t pageEnd = (address + bytes.length + pageSize - 1) & ~(pageSize - 1);

    kern_return_t result = vm_protect(mach_task_self(), (vm_address_t)pageStart, pageEnd - pageStart, NO, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
    if (result != KERN_SUCCESS) return;

    memcpy((void *)address, bytes.bytes, bytes.length);
    sys_icache_invalidate((void *)address, bytes.length);
}

- (void)applyIdentifier:(NSString *)identifier on:(BOOL)on {
    NSDictionary *patch;
    @synchronized (_patches) {
        patch = _patches[identifier];
    }
    if (!patch) return;

    NSData *bytes = on ? patch[@"on"] : patch[@"off"];
    uint64_t offset = [patch[@"offset"] unsignedLongLongValue];
    [self writeBytes:bytes atOffset:offset];
}

#pragma mark - Overlay

- (void)refreshOverlay {
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    NSMutableArray<NSDictionary *> *pills = [NSMutableArray array];

    for (NSDictionary *entry in _catalog) {
        NSString *identifier = entry[@"id"];
        BOOL on = [_active containsObject:identifier];
        if (on) {
            [entries addObject:[NSString stringWithFormat:@"%@: LIGADO", entry[@"title"]]];
        }
        [pills addObject:@{@"short": entry[@"short"], @"on": @(on)}];
    }

    [[FEOverlay shared] updateWithEntries:entries pills:pills];
}

- (NSArray<NSString *> *)activeIdentifiers {
    NSMutableArray<NSString *> *ordered = [NSMutableArray array];
    for (NSDictionary *entry in _catalog) {
        if ([_active containsObject:entry[@"id"]]) {
            [ordered addObject:entry[@"id"]];
        }
    }
    return ordered;
}

#pragma mark - Protocolo

- (NSDictionary *)handleMessage:(NSDictionary *)message {
    NSString *type = message[@"t"];
    if (![type isKindOfClass:[NSString class]]) return @{@"t": @"error"};

    if ([type isEqualToString:@"hello"]) {
        NSArray<NSString *> *active = [self activeIdentifiers];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[FEBridge shared] broadcastState:active];
        });
        return @{@"t": @"hello", @"v": @1, @"game": @"Free Fire", @"patch": @"1.0"};
    }

    if ([type isEqualToString:@"set"]) {
        NSString *identifier = message[@"id"];
        NSNumber *onNumber = message[@"on"];
        if (![identifier isKindOfClass:[NSString class]] || ![self knowsIdentifier:identifier]) {
            return @{@"t": @"ack", @"id": identifier ?: @"", @"on": @NO};
        }
        BOOL on = [onNumber boolValue];
        if (on) {
            [_active addObject:identifier];
        } else {
            [_active removeObject:identifier];
        }
        [self applyIdentifier:identifier on:on];
        [self refreshOverlay];

        NSArray<NSString *> *active = [self activeIdentifiers];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[FEBridge shared] broadcastState:active];
        });
        return @{@"t": @"ack", @"id": identifier, @"on": @(on)};
    }

    if ([type isEqualToString:@"state"]) {
        return @{@"t": @"state", @"on": [self activeIdentifiers]};
    }

    if ([type isEqualToString:@"ping"]) {
        return @{@"t": @"pong"};
    }

    return @{@"t": @"error"};
}

@end
