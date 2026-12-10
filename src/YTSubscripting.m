#import <Foundation/Foundation.h>
#import <objc/runtime.h>
static id YTDictionaryGet(NSDictionary *me, SEL _cmd, id key) {
    return [me objectForKey:key];
}
static void YTDictionarySet(NSMutableDictionary *me, SEL _cmd, id object, id key) {
    if (object == nil) {
        [me removeObjectForKey:key];
    } else {
        [me setObject:object forKey:key];
    }
}
static id YTArrayGet(NSArray *me, SEL _cmd, NSUInteger index) {
    return [me objectAtIndex:index];
}
static void YTArraySet(NSMutableArray *me, SEL _cmd, id object, NSUInteger index) {
    if (index == [me count]) {
        [me addObject:object];
    } else {
        [me replaceObjectAtIndex:index withObject:object];
    }
}
static void YTAddIfMissing(Class cls, SEL selector, IMP imp, const char *types) {
    if (cls == Nil || [cls instancesRespondToSelector:selector]) {
        return;
    }
    class_addMethod(cls, selector, imp, types);
}
__attribute__((constructor))
static void YTInstallSubscripting(void) {
    @autoreleasepool {
        YTAddIfMissing([NSDictionary class], @selector(objectForKeyedSubscript:),
                       (IMP)YTDictionaryGet, "@@:@");
        YTAddIfMissing([NSMutableDictionary class], @selector(setObject:forKeyedSubscript:),
                       (IMP)YTDictionarySet, "v@:@@");
        NSString *get = [NSString stringWithFormat:@"@@:%s", @encode(NSUInteger)];
        NSString *set = [NSString stringWithFormat:@"v@:@%s", @encode(NSUInteger)];
        YTAddIfMissing([NSArray class], @selector(objectAtIndexedSubscript:),
                       (IMP)YTArrayGet, [get UTF8String]);
        YTAddIfMissing([NSMutableArray class], @selector(setObject:atIndexedSubscript:),
                       (IMP)YTArraySet, [set UTF8String]);
    }
}
