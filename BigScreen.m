#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static const CGFloat kVirtualHeight = 744.0;
static BOOL gPicker = NO;

static CGSize RealSize(void) {
    UIScreen *s = UIScreen.mainScreen;
    CGSize n = s.nativeBounds.size;
    return CGSizeMake(MAX(n.width, n.height) / s.nativeScale,
                      MIN(n.width, n.height) / s.nativeScale);
}

static CGSize VirtualSize(void) {
    CGSize r = RealSize();
    if (gPicker) return r;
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

static void FitAll(void) {
    for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
        if (![s isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)s).windows) {
            Fit(w);
            [w layoutIfNeeded];
        }
    }
}

static void Replace(Class c, SEL sel, id block) {
    Method m = class_getInstanceMethod(c, sel);
    class_replaceMethod(c, sel, imp_implementationWithBlock(block), method_getTypeEncoding(m));
}

static void Watch(NSString *name, SEL sel, BOOL open) {
    Class c = NSClassFromString(name);
    if (!c) return;
    void (*orig)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))method_getImplementation(class_getInstanceMethod(c, sel));
    Replace(c, sel, ^(id vc, BOOL animated) {
        gPicker = open;
        FitAll();
        orig(vc, sel, animated);
    });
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
    for (NSString *name in @[@"UIDocumentPickerViewController", @"PHPickerViewController"]) {
        Watch(name, @selector(viewWillAppear:), YES);
        Watch(name, @selector(viewDidDisappear:), NO);
    }
}
__attribute__((constructor)) static void FixPicker(void) {
    Class c = UIDocumentPickerViewController.class;

    SEL two = NSSelectorFromString(@"initForOpeningContentTypes:asCopy:");
    void *(*origTwo)(void *, SEL, NSArray *, BOOL) =
        (void *(*)(void *, SEL, NSArray *, BOOL))method_getImplementation(class_getInstanceMethod(c, two));
    Replace(c, two, ^void *(void *me, NSArray *types, BOOL asCopy) {
        BOOL folder = [[types valueForKey:@"identifier"] containsObject:@"public.folder"];
        return origTwo(me, two, types, folder ? asCopy : YES);
    });

    SEL one = NSSelectorFromString(@"initForOpeningContentTypes:");
    void *(*newTwo)(void *, SEL, NSArray *, BOOL) =
        (void *(*)(void *, SEL, NSArray *, BOOL))method_getImplementation(class_getInstanceMethod(c, two));
    Replace(c, one, ^void *(void *me, NSArray *types) {
        return newTwo(me, two, types, NO);
    });

    SEL old = NSSelectorFromString(@"initWithDocumentTypes:inMode:");
    void *(*origOld)(void *, SEL, NSArray *, NSUInteger) =
        (void *(*)(void *, SEL, NSArray *, NSUInteger))method_getImplementation(class_getInstanceMethod(c, old));
    Replace(c, old, ^void *(void *me, NSArray *types, NSUInteger mode) {
        BOOL folder = [types containsObject:@"public.folder"];
        return origOld(me, old, types, (mode == 1 && !folder) ? 0 : mode);
    });
}
