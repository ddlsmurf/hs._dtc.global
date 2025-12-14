#import "DTCZeroingData.h"
#import "SecureZero.h"
#import <os/lock.h>

#pragma mark - DTCZeroingData

@implementation DTCZeroingData {
    void *_buffer;
    NSUInteger _length;
    os_unfair_lock _lock;
}

#pragma mark Lifecycle

- (instancetype)initWithBytes:(const void *)bytes length:(NSUInteger)length {
    self = [super init];
    if (self) {
        _lock = OS_UNFAIR_LOCK_INIT;

        if (length > 0 && bytes != NULL) {
            _buffer = malloc(length);
            if (_buffer == NULL) {
                return nil;
            }
            memcpy(_buffer, bytes, length);
            _length = length;
        } else {
            _buffer = NULL;
            _length = 0;
        }
    }
    return self;
}

- (instancetype)initWithBytesNoCopy:(void *)bytes
                             length:(NSUInteger)length
                       freeWhenDone:(BOOL)freeWhenDone {
    // Always copy—we need control over the memory
    self = [self initWithBytes:bytes length:length];
    if (self && freeWhenDone && bytes != NULL && length > 0) {
        secureZero(bytes, length);
        free(bytes);
    }
    return self;
}

- (void)dealloc {
    os_unfair_lock_lock(&_lock);
    if (_buffer != NULL) {
        secureZero(_buffer, _length);
        free(_buffer);
        _buffer = NULL;
    }
    os_unfair_lock_unlock(&_lock);
}

#pragma mark Factory Methods

+ (instancetype)dataWithBytes:(const void *)bytes length:(NSUInteger)length {
    return [[self alloc] initWithBytes:bytes length:length];
}

+ (instancetype)dataWithData:(NSData *)data {
    if (data == nil) {
        return [[self alloc] initWithBytes:NULL length:0];
    }
    return [[self alloc] initWithBytes:data.bytes length:data.length];
}

+ (instancetype)dataWithString:(NSString *)string {
    if (string == nil || string.length == 0) {
        return [[self alloc] initWithBytes:NULL length:0];
    }

    NSUInteger maxLength = [string maximumLengthOfBytesUsingEncoding:NSUTF8StringEncoding];
    if (maxLength == 0) {
        return [[self alloc] initWithBytes:NULL length:0];
    }

    void *buffer = malloc(maxLength);
    if (buffer == NULL) {
        return nil;
    }

    NSUInteger usedLength = 0;
    BOOL success = [string getBytes:buffer
                          maxLength:maxLength
                         usedLength:&usedLength
                           encoding:NSUTF8StringEncoding
                            options:(NSStringEncodingConversionOptions)0
                              range:NSMakeRange(0, string.length)
                     remainingRange:NULL];

    DTCZeroingData *result = nil;
    if (success && usedLength > 0) {
        result = [[self alloc] initWithBytes:buffer length:usedLength];
    }

    secureZero(buffer, maxLength);
    free(buffer);

    return result;
}

#pragma mark NSData Primitives

- (NSUInteger)length {
    os_unfair_lock_lock(&_lock);
    NSUInteger len = _length;
    os_unfair_lock_unlock(&_lock);
    return len;
}

- (const void *)bytes {
    os_unfair_lock_lock(&_lock);
    const void *ptr = _buffer;
    os_unfair_lock_unlock(&_lock);
    return ptr;
}

- (void)getBytes:(void *)buffer length:(NSUInteger)length {
    if (buffer == NULL) {
        return;
    }

    os_unfair_lock_lock(&_lock);
    if (_buffer != NULL) {
        NSUInteger copyLength = (length < _length) ? length : _length;
        memcpy(buffer, _buffer, copyLength);
    }
    os_unfair_lock_unlock(&_lock);
}

- (void)getBytes:(void *)buffer range:(NSRange)range {
    if (buffer == NULL) {
        return;
    }

    os_unfair_lock_lock(&_lock);
    if (_buffer != NULL &&
        range.location <= _length &&
        range.length <= _length - range.location) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunsafe-buffer-usage"
        memcpy(buffer, (const char *)_buffer + range.location, range.length);
#pragma clang diagnostic pop
    }
    os_unfair_lock_unlock(&_lock);
}

#pragma mark Secure Operations

- (void)zeroContents {
    os_unfair_lock_lock(&_lock);
    if (_buffer != NULL && _length > 0) {
        secureZero(_buffer, _length);
    }
    os_unfair_lock_unlock(&_lock);
}

#pragma mark Copying

- (id)copyWithZone:(NSZone *)zone {
    os_unfair_lock_lock(&_lock);
    DTCZeroingData *copy = [[DTCZeroingData alloc] initWithBytes:_buffer length:_length];
    os_unfair_lock_unlock(&_lock);
    return copy;
}

- (id)mutableCopyWithZone:(NSZone *)zone {
    // Return a regular NSMutableData—caller explicitly asked for mutability
    // and accepts the security tradeoff
    os_unfair_lock_lock(&_lock);
    NSMutableData *copy = [NSMutableData dataWithBytes:_buffer length:_length];
    os_unfair_lock_unlock(&_lock);
    return copy;
}

- (NSData *)subdataWithRange:(NSRange)range {
    os_unfair_lock_lock(&_lock);
    DTCZeroingData *result = nil;
    if (_buffer != NULL &&
        range.location <= _length &&
        range.length <= _length - range.location) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunsafe-buffer-usage"
        result = [[DTCZeroingData alloc] initWithBytes:(const char *)_buffer + range.location
                                             length:range.length];
#pragma clang diagnostic pop
    }
    os_unfair_lock_unlock(&_lock);
    return result;
}

@end