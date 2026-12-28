// 控制中心果冻弹跳 (Control Center Jelly Bounce)
// Author: Pgg
// iOS 15.0 - 17.3.1, rootless & roothide
//
// How it works:
// Instead of hooking every private Control Center class (whose names and
// hierarchies shift between iOS releases), we watch touches in SpringBoard's
// window, walk up from the hit view to the innermost Control Center element
// (round button / button module / menu item / slider / whole module tile)
// and play a squash-and-stretch jelly animation on that element's layer.
// The model transform is never touched, so system highlight / expansion
// animations keep working underneath.

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static NSString *const kCCJBPrefsPath = @"/var/mobile/Library/Preferences/com.pgg.ccjellybounce.plist";
static NSString *const kCCJBPrefsChanged = @"com.pgg.ccjellybounce.prefsChanged";
static NSString *const kCCJBSquashKey = @"ccjb.squash";
static NSString *const kCCJBWobbleXKey = @"ccjb.wobble.x";
static NSString *const kCCJBWobbleYKey = @"ccjb.wobble.y";
static NSString *const kCCJBWobbleRKey = @"ccjb.wobble.r";

static BOOL ccjbEnabled = YES;
static double ccjbStrength = 1.0;   // 0.4 - 2.4
static double ccjbSpeed = 1.0;      // 0.6 - 1.6
static BOOL ccjbHaptic = YES;
static BOOL ccjbSliderBounce = YES;
static BOOL ccjbModuleBounce = YES;
static double ccjbModuleStrength = 1.0;  // 0.4 - 2.4
static BOOL ccjbIconBounce = YES;
static double ccjbIconStrength = 1.8;    // 0.4 - 3.0

static __weak UIView *ccjbPressedView = nil;
static BOOL ccjbPressedIsSlider = NO;
static NSTimeInterval ccjbPressedAt = 0;
static CGPoint ccjbPressedPoint = {0, 0};
static NSUInteger ccjbPressToken = 0;

static double CCJBClamp(double v, double lo, double hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static void CCJBLoadPrefs(void) {
    NSDictionary *prefs = [NSDictionary dictionaryWithContentsOfFile:kCCJBPrefsPath];
    ccjbEnabled = prefs[@"enabled"] ? [prefs[@"enabled"] boolValue] : YES;
    ccjbStrength = prefs[@"strength"] ? CCJBClamp([prefs[@"strength"] doubleValue], 0.4, 2.4) : 1.0;
    ccjbSpeed = prefs[@"speed"] ? CCJBClamp([prefs[@"speed"] doubleValue], 0.6, 1.6) : 1.0;
    ccjbHaptic = prefs[@"haptic"] ? [prefs[@"haptic"] boolValue] : YES;
    ccjbSliderBounce = prefs[@"sliderBounce"] ? [prefs[@"sliderBounce"] boolValue] : YES;
    ccjbModuleBounce = prefs[@"moduleBounce"] ? [prefs[@"moduleBounce"] boolValue] : YES;
    ccjbModuleStrength = prefs[@"moduleStrength"] ? CCJBClamp([prefs[@"moduleStrength"] doubleValue], 0.4, 2.4) : 1.0;
    ccjbIconBounce = prefs[@"iconBounce"] ? [prefs[@"iconBounce"] boolValue] : YES;
    ccjbIconStrength = prefs[@"iconStrength"] ? CCJBClamp([prefs[@"iconStrength"] doubleValue], 0.4, 3.0) : 1.8;
}

static void CCJBPrefsChangedCallback(CFNotificationCenterRef center, void *observer,
                                     CFStringRef name, const void *object,
                                     CFDictionaryRef userInfo) {
    CCJBLoadPrefs();
}

// Bigger tiles squash by a smaller percentage, so the pixel movement stays
// jelly-like instead of turning into a funhouse mirror.
static double CCJBEffectiveStrength(UIView *view) {
    CGFloat biggest = MAX(CGRectGetWidth(view.bounds), CGRectGetHeight(view.bounds));
    double sizeFactor = CCJBClamp(130.0 / MAX(biggest, 1.0), 0.45, 1.0);
    return ccjbStrength * sizeFactor;
}

static void CCJBRemoveJelly(UIView *view) {
    [view.layer removeAnimationForKey:kCCJBSquashKey];
    [view.layer removeAnimationForKey:kCCJBWobbleXKey];
    [view.layer removeAnimationForKey:kCCJBWobbleYKey];
    [view.layer removeAnimationForKey:kCCJBWobbleRKey];
}

// The round icon inside a module gets an extra-large squash, like the
// liquid-glass bounce where the glyph circle stretches into an oval.
static UIView *CCJBFindIconView(UIView *view, int depth) {
    if (depth > 4) return nil;
    for (UIView *sub in view.subviews) {
        CGFloat w = CGRectGetWidth(sub.bounds);
        CGFloat h = CGRectGetHeight(sub.bounds);
        if (!sub.hidden && w >= 28 && w <= 92 && fabs(w - h) < 6 &&
            ([sub isKindOfClass:[UIImageView class]] ||
             sub.layer.cornerRadius >= w * 0.38)) {
            return sub;
        }
        UIView *found = CCJBFindIconView(sub, depth + 1);
        if (found) return found;
    }
    return nil;
}

// Finger down: quick squash, held while the finger stays down.
static void CCJBSquashDownView(UIView *view, double s) {
    CCJBRemoveJelly(view);

    CABasicAnimation *squashX = [CABasicAnimation animationWithKeyPath:@"transform.scale.x"];
    squashX.fromValue = @1.0;
    squashX.toValue = @(1.0 + 0.120 * s);
    CABasicAnimation *squashY = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
    squashY.fromValue = @1.0;
    squashY.toValue = @(1.0 - 0.150 * s);

    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[squashX, squashY];
    group.duration = 0.10 / ccjbSpeed;
    group.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    group.fillMode = kCAFillModeForwards;
    group.removedOnCompletion = NO;
    [view.layer addAnimation:group forKey:kCCJBSquashKey];
}

static void CCJBSquashDown(UIView *view) {
    double s = CCJBEffectiveStrength(view);
    if (ccjbModuleBounce) CCJBSquashDownView(view, s * ccjbModuleStrength);
    if (ccjbIconBounce) {
        UIView *icon = CCJBFindIconView(view, 0);
        if (icon && icon != view) CCJBSquashDownView(icon, s * ccjbIconStrength);
    }
}

// Finger held long enough that the system is about to expand the module:
// ease the squash back out so we never fight the expansion transition.
static void CCJBRelaxSquashView(UIView *view) {
    CALayer *presentation = view.layer.presentationLayer;
    double fromX = presentation ? presentation.transform.m11 : 1.0;
    double fromY = presentation ? presentation.transform.m22 : 1.0;
    [view.layer removeAnimationForKey:kCCJBSquashKey];

    CABasicAnimation *relaxX = [CABasicAnimation animationWithKeyPath:@"transform.scale.x"];
    relaxX.fromValue = @(fromX);
    relaxX.toValue = @1.0;
    CABasicAnimation *relaxY = [CABasicAnimation animationWithKeyPath:@"transform.scale.y"];
    relaxY.fromValue = @(fromY);
    relaxY.toValue = @1.0;

    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[relaxX, relaxY];
    group.duration = 0.18;
    group.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [view.layer addAnimation:group forKey:kCCJBSquashKey];
}

static void CCJBRelaxSquash(UIView *view) {
    CCJBRelaxSquashView(view);
    UIView *icon = CCJBFindIconView(view, 0);
    if (icon && icon != view) CCJBRelaxSquashView(icon);
}

// Finger up: overshoot wobble, x and y in opposite phase, like real jelly.
static void CCJBWobbleView(UIView *view, double s) {
    [view.layer removeAnimationForKey:kCCJBSquashKey];

    NSArray<NSNumber *> *keyTimes = @[@0.0, @0.18, @0.38, @0.58, @0.78, @1.0];
    NSArray<CAMediaTimingFunction *> *timings = @[
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut],
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut],
    ];
    NSTimeInterval duration = 0.72 / ccjbSpeed;

    CAKeyframeAnimation *wobbleX = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.x"];
    wobbleX.values = @[@(1.0 + 0.120 * s), @(1.0 - 0.095 * s), @(1.0 + 0.060 * s),
                       @(1.0 - 0.030 * s), @(1.0 + 0.014 * s), @1.0];
    wobbleX.keyTimes = keyTimes;
    wobbleX.timingFunctions = timings;
    wobbleX.duration = duration;
    [view.layer addAnimation:wobbleX forKey:kCCJBWobbleXKey];

    CAKeyframeAnimation *wobbleY = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale.y"];
    wobbleY.values = @[@(1.0 - 0.150 * s), @(1.0 + 0.120 * s), @(1.0 - 0.075 * s),
                       @(1.0 + 0.038 * s), @(1.0 - 0.017 * s), @1.0];
    wobbleY.keyTimes = keyTimes;
    wobbleY.timingFunctions = timings;
    wobbleY.duration = duration;
    [view.layer addAnimation:wobbleY forKey:kCCJBWobbleYKey];

    // A whisper of rotation makes it feel organic instead of mechanical.
    CAKeyframeAnimation *wobbleR = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
    wobbleR.values = @[@0.0, @(-0.016 * s), @(0.013 * s), @(-0.007 * s), @(0.003 * s), @0.0];
    wobbleR.keyTimes = keyTimes;
    wobbleR.timingFunctions = timings;
    wobbleR.duration = duration;
    [view.layer addAnimation:wobbleR forKey:kCCJBWobbleRKey];
}

static void CCJBWobble(UIView *view, double strengthScale) {
    double s = CCJBEffectiveStrength(view) * strengthScale;
    if (ccjbModuleBounce) CCJBWobbleView(view, s * ccjbModuleStrength);
    if (ccjbIconBounce) {
        UIView *icon = CCJBFindIconView(view, 0);
        if (icon && icon != view) CCJBWobbleView(icon, s * ccjbIconStrength);
    }
}

// Walk up from the hit view to the innermost Control Center element.
// Returns nil for anything that is not Control Center UI, so lock screen,
// home screen and apps are never affected.
static UIView *CCJBCandidateForView(UIView *view, BOOL *isSlider) {
    if (isSlider) *isSlider = NO;
    UIView *current = view;
    while (current) {
        NSString *name = NSStringFromClass([current class]);

        if ([name isEqualToString:@"CCUIContinuousSliderView"] ||
            [name isEqualToString:@"CCUIModuleSliderView"]) {
            if (isSlider) *isSlider = YES;
            return current;
        }
        if ([name isEqualToString:@"CCUIButtonModuleView"] ||
            [name isEqualToString:@"CCUIRoundButton"] ||
            [name isEqualToString:@"CCUILabeledRoundButton"] ||
            [name isEqualToString:@"CCUIMenuModuleItemView"] ||
            [name isEqualToString:@"CCUIControlCenterButton"]) {
            return current;
        }
        if ([name isEqualToString:@"CCUIContentModuleContentContainerView"]) {
            return current;
        }
        // Third-party / future modules: a CCUI...ModuleView that is not a
        // container, scroller or background is a tappable module surface.
        if ([name hasPrefix:@"CCUI"] && [name hasSuffix:@"ModuleView"] &&
            ![name containsString:@"Collection"] &&
            ![name containsString:@"Background"] &&
            ![name containsString:@"Container"]) {
            return current;
        }
        current = current.superview;
    }
    return nil;
}

static BOOL CCJBIsUsableCandidate(UIView *candidate, UIWindow *window) {
    if (!candidate || candidate.hidden || candidate.alpha < 0.05) return NO;
    CGFloat w = CGRectGetWidth(candidate.bounds);
    CGFloat h = CGRectGetHeight(candidate.bounds);
    if (w < 28.0 || h < 28.0) return NO;
    // A module expanded to (nearly) full screen should not jelly as a whole;
    // the small buttons inside it still can.
    if (window) {
        if (w > CGRectGetWidth(window.bounds) * 0.96) return NO;
        if (h > CGRectGetHeight(window.bounds) * 0.55) return NO;
    }
    return YES;
}

%hook UIWindow

- (void)sendEvent:(UIEvent *)event {
    %orig;

    if (!ccjbEnabled || event.type != UIEventTypeTouches) return;

    for (UITouch *touch in event.allTouches) {
        if (touch.window != self) continue;

        switch (touch.phase) {
            case UITouchPhaseBegan: {
                if (ccjbPressedView) break; // one jelly at a time
                BOOL isSlider = NO;
                UIView *candidate = CCJBCandidateForView(touch.view, &isSlider);
                if (isSlider && !ccjbSliderBounce) break;
                if (!CCJBIsUsableCandidate(candidate, self)) break;

                ccjbPressedView = candidate;
                ccjbPressedIsSlider = isSlider;
                ccjbPressedAt = CACurrentMediaTime();
                ccjbPressedPoint = [touch locationInView:self];
                NSUInteger token = ++ccjbPressToken;

                CCJBSquashDown(candidate);
                if (ccjbHaptic) {
                    UIImpactFeedbackGenerator *feedback =
                        [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
                    [feedback impactOccurred];
                }
                // Long press: hand the module back to the system untouched.
                __weak UIView *weakCandidate = candidate;
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.42 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{
                    if (ccjbPressToken == token && ccjbPressedView == weakCandidate && weakCandidate) {
                        CCJBRelaxSquash(weakCandidate);
                    }
                });
                break;
            }
            case UITouchPhaseMoved: {
                if (!ccjbPressedView || ccjbPressedIsSlider) break;
                CGPoint point = [touch locationInView:self];
                CGFloat dx = point.x - ccjbPressedPoint.x;
                CGFloat dy = point.y - ccjbPressedPoint.y;
                // Dragging away (scrolling / dismissing CC): let go quietly.
                if (sqrt(dx * dx + dy * dy) > 80.0) {
                    CCJBRelaxSquash(ccjbPressedView);
                    ccjbPressedView = nil;
                    ccjbPressToken++;
                }
                break;
            }
            case UITouchPhaseEnded:
            case UITouchPhaseCancelled: {
                UIView *pressed = ccjbPressedView;
                if (!pressed) break;
                BOOL isSlider = NO;
                UIView *candidate = CCJBCandidateForView(touch.view, &isSlider);
                if (candidate != pressed && ![touch.view isDescendantOfView:pressed]) break;

                NSTimeInterval held = CACurrentMediaTime() - ccjbPressedAt;
                ccjbPressedView = nil;
                ccjbPressToken++;
                if (held <= 0.42) {
                    CCJBWobble(pressed, touch.phase == UITouchPhaseCancelled ? 0.6 : 1.0);
                }
                break;
            }
            default:
                break;
        }
    }
}

%end

%ctor {
    CCJBLoadPrefs();
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                    CCJBPrefsChangedCallback,
                                    (__bridge CFStringRef)kCCJBPrefsChanged,
                                    NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    %init;
}
