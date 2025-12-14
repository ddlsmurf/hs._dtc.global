#import "UnswappableStorage.h"
#import "DTCZeroingData.h"
#import "SecureZero.h"
#import <sys/mman.h>
#import <pthread.h>

#pragma mark - Types

typedef struct {
    void *data;
    size_t length;
    size_t allocSize;
} UnswappableBlock;

#pragma mark - Static State

static pthread_rwlock_t storageLock = PTHREAD_RWLOCK_INITIALIZER;
static NSMutableDictionary<NSString *, NSValue *> *storage = nil;
static BOOL cleanupRegistered = NO;

#pragma mark - Private Helpers

static void initializeIfNeeded(void) {
    if (storage != nil) {
        return;
    }

    pthread_rwlock_wrlock(&storageLock);
    if (storage == nil) {
        storage = [NSMutableDictionary new];
        UnswappableStorageRegisterCleanup();
    }
    pthread_rwlock_unlock(&storageLock);
}

static void wipeAndFreeBlock(UnswappableBlock *block) {
    if (block->data != NULL) {
        secureZero(block->data, block->allocSize);
        munlock(block->data, block->allocSize);
        free(block->data);
        block->data = NULL;
    }
}

static void *allocateLockedBuffer(size_t length, size_t *outAllocSize) {
    if (length == 0) {
        return NULL;
    }

    size_t pageSize = (size_t)getpagesize();
    size_t allocSize = ((length + pageSize - 1) / pageSize) * pageSize;

    if (allocSize < length) {
        return NULL;
    }

    void *buffer = NULL;
    if (posix_memalign(&buffer, pageSize, allocSize) != 0) {
        return NULL;
    }

    if (mlock(buffer, allocSize) != 0) {
        free(buffer);
        return NULL;
    }

    memset(buffer, 0, allocSize);

    *outAllocSize = allocSize;
    return buffer;
}

static void atexitHandler(void) {
    if (storage == nil) {
        return;
    }

    NSMutableArray<NSValue *> *blocksToWipe = [NSMutableArray new];

    pthread_rwlock_wrlock(&storageLock);
    for (NSString *key in storage) {
        NSValue *value = storage[key];
        if (value != nil) {
            [blocksToWipe addObject:value];
        }
    }
    [storage removeAllObjects];
    pthread_rwlock_unlock(&storageLock);

    for (NSValue *value in blocksToWipe) {
        UnswappableBlock block;
        [value getValue:&block];
        wipeAndFreeBlock(&block);
    }
}

#pragma mark - Public API

void UnswappableStorageRegisterCleanup(void) {
    if (!cleanupRegistered) {
        cleanupRegistered = YES;
        atexit(atexitHandler);
    }
}

BOOL UnswappableStorageSet(NSString *key, NSData *data) {
    if (key == nil || data == nil || data.length == 0) {
        return NO;
    }

    initializeIfNeeded();

    NSString *keyCopy = [key copy];

    size_t allocSize = 0;
    void *newBuffer = allocateLockedBuffer(data.length, &allocSize);
    if (newBuffer == NULL) {
        return NO;
    }

    memcpy(newBuffer, data.bytes, data.length);

    UnswappableBlock newBlock = {
        .data = newBuffer,
        .length = data.length,
        .allocSize = allocSize
    };
    NSValue *newValue = [NSValue valueWithBytes:&newBlock objCType:@encode(UnswappableBlock)];

    UnswappableBlock oldBlock = { .data = NULL, .length = 0, .allocSize = 0 };
    BOOL hadOldValue = NO;

    pthread_rwlock_wrlock(&storageLock);
    {
        NSValue *oldValue = storage[keyCopy];
        if (oldValue != nil) {
            [oldValue getValue:&oldBlock];
            hadOldValue = YES;
        }
        storage[keyCopy] = newValue;
    }
    pthread_rwlock_unlock(&storageLock);

    if (hadOldValue) {
        wipeAndFreeBlock(&oldBlock);
    }

    return YES;
}

DTCZeroingData * _Nullable UnswappableStorageCopyData(NSString *key) {
    if (key == nil) {
        return nil;
    }

    initializeIfNeeded();

    DTCZeroingData *result = nil;

    pthread_rwlock_rdlock(&storageLock);
    {
        NSValue *value = storage[key];
        if (value != nil) {
            UnswappableBlock block;
            [value getValue:&block];
            result = [DTCZeroingData dataWithBytes:block.data length:block.length];
        }
    }
    pthread_rwlock_unlock(&storageLock);

    return result;
}

BOOL UnswappableStorageAccess(NSString *key, void (NS_NOESCAPE ^block)(const void *data, size_t length)) {
    if (key == nil || block == nil) {
        return NO;
    }

    initializeIfNeeded();

    BOOL found = NO;

    pthread_rwlock_rdlock(&storageLock);
    {
        NSValue *value = storage[key];
        if (value != nil) {
            UnswappableBlock storedBlock;
            [value getValue:&storedBlock];
            found = YES;
            block(storedBlock.data, storedBlock.length);
        }
    }
    pthread_rwlock_unlock(&storageLock);

    return found;
}

void UnswappableStorageRemove(NSString *key) {
    if (key == nil) {
        return;
    }

    initializeIfNeeded();

    UnswappableBlock block = { .data = NULL, .length = 0, .allocSize = 0 };
    BOOL hadValue = NO;

    pthread_rwlock_wrlock(&storageLock);
    {
        NSValue *value = storage[key];
        if (value != nil) {
            [value getValue:&block];
            hadValue = YES;
            [storage removeObjectForKey:key];
        }
    }
    pthread_rwlock_unlock(&storageLock);

    if (hadValue) {
        wipeAndFreeBlock(&block);
    }
}

void UnswappableStorageRemoveAll(void) {
    initializeIfNeeded();

    NSMutableArray<NSValue *> *blocksToWipe = [NSMutableArray new];

    pthread_rwlock_wrlock(&storageLock);
    {
        for (NSString *key in storage) {
            NSValue *value = storage[key];
            if (value != nil) {
                [blocksToWipe addObject:value];
            }
        }
        [storage removeAllObjects];
    }
    pthread_rwlock_unlock(&storageLock);

    for (NSValue *value in blocksToWipe) {
        UnswappableBlock block;
        [value getValue:&block];
        wipeAndFreeBlock(&block);
    }
}

BOOL UnswappableStorageContainsKey(NSString *key) {
    if (key == nil) {
        return NO;
    }

    initializeIfNeeded();

    BOOL result = NO;
    pthread_rwlock_rdlock(&storageLock);
    {
        result = (storage[key] != nil);
    }
    pthread_rwlock_unlock(&storageLock);

    return result;
}

NSUInteger UnswappableStorageCount(void) {
    initializeIfNeeded();

    NSUInteger count = 0;
    pthread_rwlock_rdlock(&storageLock);
    {
        count = storage.count;
    }
    pthread_rwlock_unlock(&storageLock);

    return count;
}
