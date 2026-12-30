//
//  Overlay.h
//  FFExternalPatch
//
//  Ventana transparente encima del juego con la lista de funciones activas y
//  la tira de botones, como se ve en el panel del video.
//

#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface FEOverlay : NSObject

+ (instancetype)shared;

- (void)installIfNeeded;

/// entries: textos ya armados ("HS PEITO: LIGADO").
/// pills: diccionarios @{@"short": NSString, @"on": NSNumber}.
- (void)updateWithEntries:(NSArray<NSString *> *)entries
                    pills:(NSArray<NSDictionary *> *)pills;

@end

NS_ASSUME_NONNULL_END
