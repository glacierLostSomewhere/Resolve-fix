#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static const CGFloat kVirtualHeight = 744.0;

static CGSize RealSize(void) {
    UIScreen *s = UIScreen.mainScreen;
    CGSize n = s.nativeBounds.size;
    return CGSizeMake(MAX(n.width, n.height) / s.nativeScale,
                      MIN(n.width, n.height) / s.nativeScale);
}

static CGSize VirtualSize(void) {
    CGSize r = RealSize();
    return CGSizeMake(round(kVirtualHeight * r.width / r.height), kVirtualHeight);
}

static void Fit(UIWindow *w) {
    if (w.windowLevel != UIWindowLevelNormal) return;
    CGSize r = RealSize(), v = VirtualSize();
    CGFloat k = r.height / v.height;
    w.bounds = CGRectMake(0, 0, v.width, v.height);
    w.center = CGPointMake(r.width / 2, r.height / 2);
    w.transform = CGAffineTransformMakeScale(k, k);
}

static void Replace(Class c, SEL sel, id block) {
    Method m = class_getInstanceMethod(c, sel);
    class_replaceMethod(c, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m));
}

__attribute__((constructor)) static void Init(void) {
    Replace(UIScreen.class, @selector(bounds), ^CGRect(UIScreen *s) {
        CGSize v = VirtualSize();
        return CGRectMake(0, 0, v.width, v.height);
    });
    Replace(UIDevice.class, @selector(userInterfaceIdiom), ^NSInteger(UIDevice *d) {
        return UIUserInterfaceIdiomPad;
    });
    SEL sel = @selector(layoutSubviews);
    Method m = class_getInstanceMethod(UIWindow.class, sel);
    void (*orig)(id, SEL) = (void (*)(id, SEL))method_getImplementation(m);
    Replace(UIWindow.class, sel, ^(UIWindow *w) {
        Fit(w);
        orig(w, sel);
    });
    [NSNotificationCenter.defaultCenter addObserverForName:UIWindowDidBecomeVisibleNotification
        object:nil queue:nil usingBlock:^(NSNotification *n) {
            Fit((UIWindow *)n.object);
        }];
}
