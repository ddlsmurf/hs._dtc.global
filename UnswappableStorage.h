#import <Foundation/Foundation.h>

@class DTCZeroingData;

NS_ASSUME_NONNULL_BEGIN

/**
 * Store data in mlock'd memory that won't be swapped to disk.
 *
 * @param key   Unique identifier for this data block (will be copied)
 * @param data  Data to store (will be copied into locked memory)
 * @return YES if successful, NO if allocation or mlock failed
 *
 * @note Thread-safe. If key already exists, old data is securely wiped first.
 */
BOOL UnswappableStorageSet(NSString *key, NSData *data);

/**
 * Retrieve a copy of data from unswappable storage.
 *
 * @param key  Identifier for the data block
 * @return DTCZeroingData copy that wipes on dealloc, or nil if not found
 *
 * @warning The returned data is a copy in regular (swappable) heap memory,
 *          but will be securely zeroed when deallocated.
 *          For sensitive operations, prefer UnswappableStorageAccess().
 */
DTCZeroingData * _Nullable UnswappableStorageCopyData(NSString *key);

/**
 * Access data in-place without copying to unprotected memory.
 *
 * @param key    Identifier for the data block
 * @param block  Block to execute with pointer to locked memory.
 *               Do NOT store or return the pointer; it's only valid during the block.
 * @return YES if key was found and block was executed, NO otherwise
 *
 * @note The lock is held during block execution. Keep work minimal to avoid contention.
 */
BOOL UnswappableStorageAccess(NSString *key, void (NS_NOESCAPE ^block)(const void *data, size_t length));

/**
 * Remove and securely wipe a data block from storage.
 *
 * @param key  Identifier for the data block to remove
 */
void UnswappableStorageRemove(NSString *key);

/**
 * Remove and securely wipe all stored data blocks.
 */
void UnswappableStorageRemoveAll(void);

/**
 * Check if a key exists in storage.
 *
 * @param key  Identifier to check
 * @return YES if key exists, NO otherwise
 */
BOOL UnswappableStorageContainsKey(NSString *key);

/**
 * Get the number of stored data blocks.
 *
 * @return Count of stored items
 */
NSUInteger UnswappableStorageCount(void);

/**
 * Register cleanup to zero all memory on process exit.
 * Called automatically on first use, but can be called explicitly.
 */
void UnswappableStorageRegisterCleanup(void);

NS_ASSUME_NONNULL_END
