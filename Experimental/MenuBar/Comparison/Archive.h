#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN
@interface ReferenceArchive : NSObject
@property(nonatomic, readonly) CALayer *root;
+ (nullable instancetype)loadURL:(NSURL *)url error:(NSError **)error;
- (BOOL)showState:(NSString *)name speed:(float)speed;
@end
NS_ASSUME_NONNULL_END
