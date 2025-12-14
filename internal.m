@import Cocoa;
@import LuaSkin;
#import "UnswappableStorage.h"
#import "DTCZeroingData.h"
#import <pthread.h>

static NSMutableDictionary *regularStorage = nil;
static pthread_rwlock_t regularStorageLock = PTHREAD_RWLOCK_INITIALIZER;

#pragma mark - Regular (Insecure) Storage

static void initializeRegularStorageIfNeeded(void) {
  if (regularStorage != nil) {
    return;
  }
  pthread_rwlock_wrlock(&regularStorageLock);
  if (regularStorage == nil) {
    regularStorage = [NSMutableDictionary new];
  }
  pthread_rwlock_unlock(&regularStorageLock);
}

/// hs._dtc.global.set(key, value) -> boolean
/// Function
/// Store a simple Lua value in regular (swappable) memory
///
/// Parameters:
///  * key - String key to store the value under
///  * value - A simple Lua value (string, number, table without metatable, boolean)
///
/// Returns:
///  * true if successful, false otherwise
///
/// Notes:
///  * This is NOT secure - values can be swapped to disk
///  * Storage persists across Hammerspoon config reloads (same process)
///  * **CANNOT** store functions, closures, userdata, threads, or tables with metatables
///  * These types contain references to the Lua state and become invalid on reload
///  * Attempting to store invalid types will raise an error
///  * Setting nil removes the key
static int global_set(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TSTRING, LS_TANY | LS_TOPTIONAL, LS_TBREAK];

  NSString *key = [skin toNSObjectAtIndex:1];
  if (key == nil || key.length == 0) {
    lua_pushboolean(L, NO);
    return 1;
  }

  initializeRegularStorageIfNeeded();

  if (lua_isnoneornil(L, 2)) {
    pthread_rwlock_wrlock(&regularStorageLock);
    [regularStorage removeObjectForKey:key];
    pthread_rwlock_unlock(&regularStorageLock);
    lua_pushboolean(L, YES);
    return 1;
  }

  int valueType = lua_type(L, 2);
  if (valueType == LUA_TFUNCTION || valueType == LUA_TUSERDATA || valueType == LUA_TTHREAD) {
    luaL_error(L, "cannot store functions, userdata, or threads - they become invalid on config reload");
    return 0;
  }

  if (valueType == LUA_TTABLE) {
    lua_pushvalue(L, 2);
    if (lua_getmetatable(L, -1)) {
      lua_pop(L, 2);
      luaL_error(L, "cannot store tables with metatables - metatables become invalid on config reload");
      return 0;
    }
    lua_pop(L, 1);
  }

  id value = [skin toNSObjectAtIndex:2];
  if (value == nil) {
    lua_pushboolean(L, NO);
    return 1;
  }

  pthread_rwlock_wrlock(&regularStorageLock);
  regularStorage[key] = value;
  pthread_rwlock_unlock(&regularStorageLock);

  lua_pushboolean(L, YES);
  return 1;
}

/// hs._dtc.global.get(key) -> value | nil
/// Function
/// Retrieve a value from regular (swappable) memory
///
/// Parameters:
///  * key - String key to retrieve
///
/// Returns:
///  * The stored value, or nil if not found
static int global_get(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TSTRING, LS_TBREAK];

  NSString *key = [skin toNSObjectAtIndex:1];
  if (key == nil || key.length == 0) {
    lua_pushnil(L);
    return 1;
  }

  initializeRegularStorageIfNeeded();

  id value = nil;
  pthread_rwlock_rdlock(&regularStorageLock);
  value = regularStorage[key];
  pthread_rwlock_unlock(&regularStorageLock);

  if (value == nil) {
    lua_pushnil(L);
  } else {
    [skin pushNSObject:value];
  }
  return 1;
}

/// hs._dtc.global.remove(key) -> nil
/// Function
/// Remove a value from regular storage
///
/// Parameters:
///  * key - String key to remove
///
/// Returns:
///  * nil
static int global_remove(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TSTRING, LS_TBREAK];

  NSString *key = [skin toNSObjectAtIndex:1];
  if (key != nil && key.length > 0) {
    initializeRegularStorageIfNeeded();
    pthread_rwlock_wrlock(&regularStorageLock);
    [regularStorage removeObjectForKey:key];
    pthread_rwlock_unlock(&regularStorageLock);
  }

  return 0;
}

/// hs._dtc.global.removeAll() -> nil
/// Function
/// Remove all values from regular storage
///
/// Parameters:
///  * *none*
///
/// Returns:
///  * nil
static int global_removeAll(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TBREAK];

  initializeRegularStorageIfNeeded();
  pthread_rwlock_wrlock(&regularStorageLock);
  [regularStorage removeAllObjects];
  pthread_rwlock_unlock(&regularStorageLock);

  return 0;
}

/// hs._dtc.global.containsKey(key) -> boolean
/// Function
/// Check if a key exists in regular storage
///
/// Parameters:
///  * key - String key to check
///
/// Returns:
///  * true if key exists, false otherwise
static int global_containsKey(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TSTRING, LS_TBREAK];

  NSString *key = [skin toNSObjectAtIndex:1];
  if (key == nil || key.length == 0) {
    lua_pushboolean(L, NO);
    return 1;
  }

  initializeRegularStorageIfNeeded();

  BOOL exists = NO;
  pthread_rwlock_rdlock(&regularStorageLock);
  exists = (regularStorage[key] != nil);
  pthread_rwlock_unlock(&regularStorageLock);

  lua_pushboolean(L, exists);
  return 1;
}

/// hs._dtc.global.count() -> number
/// Function
/// Get the number of items in regular storage
///
/// Parameters:
///  * *none*
///
/// Returns:
///  * Number of stored items
static int global_count(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TBREAK];

  initializeRegularStorageIfNeeded();

  NSUInteger count = 0;
  pthread_rwlock_rdlock(&regularStorageLock);
  count = regularStorage.count;
  pthread_rwlock_unlock(&regularStorageLock);

  lua_pushinteger(L, (lua_Integer)count);
  return 1;
}

#pragma mark - Unswappable (Secure) Storage

/// hs._dtc.global.unswappableSet(key, value) -> boolean
/// Function
/// Store a string value in unswappable (mlock'd) memory
///
/// Parameters:
///  * key - String key to store the value under
///  * value - String value to store
///
/// Returns:
///  * true if successful, false otherwise
///
/// Notes:
///  * Values are stored in mlock'd memory that won't be swapped to disk
///  * Only string values are supported for secure storage
///  * Memory is securely wiped when removed or on process exit
static int global_unswappableSet(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TSTRING, LS_TSTRING, LS_TBREAK];

  NSString *key = [skin toNSObjectAtIndex:1];
  NSString *value = [skin toNSObjectAtIndex:2];

  if (key == nil || key.length == 0 || value == nil) {
    lua_pushboolean(L, NO);
    return 1;
  }

  DTCZeroingData *data = [DTCZeroingData dataWithString:value];
  if (data == nil) {
    lua_pushboolean(L, NO);
    return 1;
  }

  BOOL success = UnswappableStorageSet(key, data);
  lua_pushboolean(L, success);
  return 1;
}

/// hs._dtc.global.unswappableGet(key) -> string | nil
/// Function
/// Retrieve a string value from unswappable memory
///
/// Parameters:
///  * key - String key to retrieve
///
/// Returns:
///  * The stored string value, or nil if not found
///
/// Notes:
///  * The returned value is a copy in regular memory
///  * Original remains in unswappable storage
static int global_unswappableGet(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TSTRING, LS_TBREAK];

  NSString *key = [skin toNSObjectAtIndex:1];
  if (key == nil || key.length == 0) {
    lua_pushnil(L);
    return 1;
  }

  DTCZeroingData *data = UnswappableStorageCopyData(key);
  if (data == nil || data.length == 0) {
    lua_pushnil(L);
    return 1;
  }

  NSString *value = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
  if (value == nil) {
    lua_pushnil(L);
  } else {
    [skin pushNSObject:value];
  }
  return 1;
}

/// hs._dtc.global.unswappableRemove(key) -> nil
/// Function
/// Remove and securely wipe a value from unswappable storage
///
/// Parameters:
///  * key - String key to remove
///
/// Returns:
///  * nil
static int global_unswappableRemove(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TSTRING, LS_TBREAK];

  NSString *key = [skin toNSObjectAtIndex:1];
  if (key != nil && key.length > 0) {
    UnswappableStorageRemove(key);
  }

  return 0;
}

/// hs._dtc.global.unswappableRemoveAll() -> nil
/// Function
/// Remove and securely wipe all values from unswappable storage
///
/// Parameters:
///  * *none*
///
/// Returns:
///  * nil
static int global_unswappableRemoveAll(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TBREAK];

  UnswappableStorageRemoveAll();
  return 0;
}

/// hs._dtc.global.unswappableContainsKey(key) -> boolean
/// Function
/// Check if a key exists in unswappable storage
///
/// Parameters:
///  * key - String key to check
///
/// Returns:
///  * true if key exists, false otherwise
static int global_unswappableContainsKey(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TSTRING, LS_TBREAK];

  NSString *key = [skin toNSObjectAtIndex:1];
  if (key == nil || key.length == 0) {
    lua_pushboolean(L, NO);
    return 1;
  }

  BOOL exists = UnswappableStorageContainsKey(key);
  lua_pushboolean(L, exists);
  return 1;
}

/// hs._dtc.global.unswappableCount() -> number
/// Function
/// Get the number of items in unswappable storage
///
/// Parameters:
///  * *none*
///
/// Returns:
///  * Number of stored items
static int global_unswappableCount(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin checkArgs:LS_TBREAK];

  NSUInteger count = UnswappableStorageCount();
  lua_pushinteger(L, (lua_Integer)count);
  return 1;
}

#pragma mark - Module Setup

static const luaL_Reg globalLib[] = {
  {"set", global_set},
  {"get", global_get},
  {"remove", global_remove},
  {"removeAll", global_removeAll},
  {"containsKey", global_containsKey},
  {"count", global_count},

  {"unswappableSet", global_unswappableSet},
  {"unswappableGet", global_unswappableGet},
  {"unswappableRemove", global_unswappableRemove},
  {"unswappableRemoveAll", global_unswappableRemoveAll},
  {"unswappableContainsKey", global_unswappableContainsKey},
  {"unswappableCount", global_unswappableCount},

  {NULL, NULL}
};

static int global_getConstants(lua_State *L) {
  lua_newtable(L);
  return 1;
}

static const luaL_Reg metalib[] = {
  {"_getConstants", global_getConstants},
  {NULL, NULL}
};

int luaopen_hs__dtc_global_internal(lua_State *L) {
  LuaSkin *skin = [LuaSkin sharedWithState:L];
  [skin registerLibrary:"hs._dtc.global.internal" functions:metalib metaFunctions:nil];
  [skin registerLibrary:"hs._dtc.global" functions:globalLib metaFunctions:nil];

  return 1;
}
