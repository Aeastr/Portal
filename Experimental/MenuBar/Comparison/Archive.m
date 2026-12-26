#import "Archive.h"

// Private QuartzCore interfaces, used only by this local inspection executable.
@protocol PackageReader <NSObject>
+ (id)packageWithContentsOfURL:(NSURL *)url type:(NSString *)type options:(NSDictionary *)options error:(NSError **)error;
- (CALayer *)rootLayer;
@end
@protocol StateDriver
- (instancetype)initWithLayer:(CALayer *)layer;
- (void)setState:(id)state ofLayer:(CALayer *)layer transitionSpeed:(float)speed;
@end
@interface CALayer (ReferenceStates)
- (id)stateWithName:(NSString *)name;
@end

@implementation ReferenceArchive {
    id<PackageReader> _package;
    id<StateDriver> _driver;
}
+ (instancetype)loadURL:(NSURL *)url error:(NSError **)error {
    Class<PackageReader> reader = NSClassFromString(@"CAPackage");
    Class driver = NSClassFromString(@"CAStateController");
    if (![reader respondsToSelector:@selector(packageWithContentsOfURL:type:options:error:)] ||
        ![driver instancesRespondToSelector:@selector(initWithLayer:)] ||
        ![driver instancesRespondToSelector:@selector(setState:ofLayer:transitionSpeed:)] ||
        ![CALayer instancesRespondToSelector:@selector(stateWithName:)]) {
        *error = [NSError errorWithDomain:@"ReferenceArchive" code:1 userInfo:@{
            NSLocalizedDescriptionKey: @"This Mac lacks the QuartzCore archive interfaces."}];
        return nil;
    }
    ReferenceArchive *result = [self new];
    result->_package = [reader packageWithContentsOfURL:url type:@"com.apple.coreanimation-archive"
                                               options:nil error:error];
    if (!result->_package) return nil;
    result->_root = [result->_package rootLayer];
    result->_driver = [(id<StateDriver>)[driver alloc] initWithLayer:result.root];
    return result;
}
- (BOOL)showState:(NSString *)name speed:(float)speed {
    id state = [self.root stateWithName:name];
    if (!state) return NO;
    [_driver setState:state ofLayer:self.root transitionSpeed:speed];
    return YES;
}
@end
