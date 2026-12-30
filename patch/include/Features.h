//
//  Features.h
//  FFExternalPatch
//
//  Registro de las 16 funciones del panel y su parcheo en memoria.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface FEFeatures : NSObject

+ (instancetype)shared;

/// Carga los offsets de FFExternalOffsets.json (en el bundle del juego) si existe.
- (void)loadOffsets;

/// Responde un mensaje del protocolo (hello, set, state, ping).
- (NSDictionary *)handleMessage:(NSDictionary *)message;

@end

NS_ASSUME_NONNULL_END
