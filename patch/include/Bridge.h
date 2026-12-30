//
//  Bridge.h
//  FFExternalPatch
//
//  Servidor TCP en 127.0.0.1:4711 que habla con la app del panel.
//  Protocolo: una línea JSON por mensaje (ver docs/protocol.md).
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NSDictionary *_Nullable (^FEMessageHandler)(NSDictionary *message);

@interface FEBridge : NSObject

+ (instancetype)shared;

- (void)startWithPort:(uint16_t)port handler:(FEMessageHandler)handler;
- (void)sendToAll:(NSDictionary *)message;
- (void)broadcastState:(NSArray<NSString *> *)activeIdentifiers;
- (void)stop;

@end

NS_ASSUME_NONNULL_END
