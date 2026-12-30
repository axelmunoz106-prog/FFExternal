//
//  Overlay.mm
//  FFExternalPatch
//

#import "Overlay.h"

@interface FEOverlayView : UIView
@property (nonatomic, copy) NSArray<NSString *> *entries;
@property (nonatomic, copy) NSArray<NSDictionary *> *pills;
@end

@implementation FEOverlayView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        _entries = @[];
        _pills = @[];
    }
    return self;
}

- (void)setEntries:(NSArray<NSString *> *)entries {
    _entries = [entries copy];
    [self setNeedsDisplay];
}

- (void)setPills:(NSArray<NSDictionary *> *)pills {
    _pills = [pills copy];
    [self setNeedsDisplay];
}

static UIColor *FEColor(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (!context) return;

    CGFloat topInset = self.safeAreaInsets.top;
    CGFloat bottomInset = self.safeAreaInsets.bottom;
    UIColor *violet = FEColor(0.545, 0.361, 0.965, 1.0);
    UIColor *violetSoft = FEColor(0.729, 0.643, 0.996, 1.0);

    // Lista de funciones activas arriba a la izquierda.
    if (self.entries.count > 0) {
        CGFloat width = MIN(self.bounds.size.width - 24.0, 236.0);
        CGFloat rowHeight = 21.0;
        CGFloat height = self.entries.count * rowHeight + 18.0;
        CGRect box = CGRectMake(12.0, topInset + 12.0, width, height);

        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:box cornerRadius:10.0];
        [FEColor(0.07, 0.07, 0.11, 0.92) setFill];
        [path fill];
        [[violet colorWithAlphaComponent:0.45] setStroke];
        path.lineWidth = 1.0;
        [path stroke];

        NSDictionary *attrs = @{
            NSFontAttributeName: [UIFont systemFontOfSize:11.5 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: [UIColor whiteColor],
        };
        CGFloat y = box.origin.y + 9.0;
        for (NSString *entry in self.entries) {
            [entry drawInRect:CGRectMake(box.origin.x + 10.0, y, box.size.width - 20.0, rowHeight) withAttributes:attrs];
            y += rowHeight;
        }
    }

    // Tira de botones abajo.
    if (self.pills.count > 0) {
        CGFloat barHeight = 44.0;
        CGRect bar = CGRectMake(0.0, self.bounds.size.height - barHeight - bottomInset, self.bounds.size.width, barHeight + bottomInset);
        CGContextSetFillColorWithColor(context, [FEColor(0.0, 0.0, 0.0, 0.62) colorWithAlphaComponent:0.62].CGColor);
        CGContextFillRect(context, bar);

        NSDictionary *offAttrs = @{
            NSFontAttributeName: [UIFont systemFontOfSize:9.5 weight:UIFontWeightHeavy],
            NSForegroundColorAttributeName: FEColor(0.55, 0.56, 0.63, 1.0),
        };
        NSDictionary *onAttrs = @{
            NSFontAttributeName: [UIFont systemFontOfSize:9.5 weight:UIFontWeightHeavy],
            NSForegroundColorAttributeName: [UIColor whiteColor],
        };

        CGFloat x = 14.0;
        CGFloat y = bar.origin.y + 8.0;
        CGFloat pillHeight = 28.0;

        CGContextSaveGState(context);
        CGContextClipToRect(context, bar);
        for (NSDictionary *pill in self.pills) {
            NSString *title = pill[@"short"] ?: @"";
            BOOL on = [pill[@"on"] boolValue];
            CGSize textSize = [title sizeWithAttributes:on ? onAttrs : offAttrs];
            CGFloat pillWidth = textSize.width + 22.0;
            CGRect pillRect = CGRectMake(x, y, pillWidth, pillHeight);
            UIBezierPath *pillPath = [UIBezierPath bezierPathWithRoundedRect:pillRect cornerRadius:pillHeight / 2.0];
            [(on ? violet : FEColor(0.09, 0.09, 0.13, 0.96)) setFill];
            [pillPath fill];
            [(on ? violetSoft : FEColor(1, 1, 1, 0.08)) setStroke];
            pillPath.lineWidth = 1.0;
            [pillPath stroke];
            [title drawAtPoint:CGPointMake(x + 11.0, y + (pillHeight - textSize.height) / 2.0) withAttributes:on ? onAttrs : offAttrs];
            x += pillWidth + 8.0;
        }
        CGContextRestoreGState(context);
    }
}

@end

@implementation FEOverlay {
    UIWindow *_window;
}

+ (instancetype)shared {
    static FEOverlay *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[FEOverlay alloc] init];
    });
    return shared;
}

- (void)installIfNeeded {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self installIfNeeded];
        });
        return;
    }
    if (_window) return;
    if (![UIApplication sharedApplication]) return;

    UIWindow *window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    window.windowLevel = UIWindowLevelAlert + 1.0;
    window.backgroundColor = [UIColor clearColor];
    window.userInteractionEnabled = NO;

    UIViewController *controller = [[UIViewController alloc] init];
    controller.view = [[FEOverlayView alloc] initWithFrame:window.bounds];
    controller.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    window.rootViewController = controller;
    window.hidden = NO;
    _window = window;

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(orientationChanged:)
                                                 name:UIDeviceOrientationDidChangeNotification
                                               object:nil];
}

- (void)orientationChanged:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_window) {
            self->_window.frame = [UIScreen mainScreen].bounds;
        }
    });
}

- (void)updateWithEntries:(NSArray<NSString *> *)entries pills:(NSArray<NSDictionary *> *)pills {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self installIfNeeded];
        FEOverlayView *view = (FEOverlayView *)self->_window.rootViewController.view;
        if ([view isKindOfClass:[FEOverlayView class]]) {
            view.entries = entries;
            view.pills = pills;
        }
    });
}

@end
