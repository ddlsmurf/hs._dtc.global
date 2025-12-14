#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/**
 * An immutable NSData subclass that securely wipes its contents when deallocated.
 *
 * Use this for sensitive data that must not linger in memory after use.
 * The underlying buffer is zeroed before being freed.
 *
 * @warning The buffer is NOT mlock'd and can be swapped to disk.
 *          Use UnswappableStorage if you need to prevent swapping.
 */
@interface DTCZeroingData : NSData

/**
 * Create from existing bytes (copies and will zero on dealloc).
 */
+ (instancetype)dataWithBytes:(nullable const void *)bytes length:(NSUInteger)length;

/**
 * Create from existing NSData (copies and will zero on dealloc).
 */
+ (instancetype)dataWithData:(NSData *)data;

/**
 * Create by securely copying a string's UTF-8 representation.
 */
+ (instancetype)dataWithString:(NSString *)string;

/**
 * Securely zero the contents immediately (before dealloc).
 * After calling this, the data reads as all zeros but length is preserved.
 */
- (void)zeroContents;

@end

NS_ASSUME_NONNULL_END