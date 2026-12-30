//
//  main.mm
//  FFExternalPatch
//
//  Punto de entrada de la dylib inyectada en Free Fire: arranca el servidor
//  local del panel (puerto 4711) y la ventana encima del juego.
//

#import <UIKit/UIKit.h>

#import "Bridge.h"
#import "Features.h"
#import "Overlay.h"

static const uint16_t kFFExternalPort = 4711;

static void FEPatchBootstrap(void) {
    @autoreleasepool {
        FEFeatures *features = [FEFeatures shared];
        [features loadOffsets];

        [[FEBridge shared] startWithPort:kFFExternalPort handler:^NSDictionary *(NSDictionary *message) {
            return [features handleMessage:message];
        }];

        // El overlay necesita que UIApplication ya exista: se intenta en varios momentos.
        void (^install)(void) = ^{
            [[FEOverlay shared] installIfNeeded];
        };
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), install);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), install);
    }
}

__attribute__((constructor))
static void FEPatchInit(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        FEPatchBootstrap();
    });
}
