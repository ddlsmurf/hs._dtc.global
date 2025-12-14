# hs._dtc.global - Global key-value storage for Hammerspoon

A Hammerspoon extension providing both regular and secure (unswappable) global key-value storage using Objective-C globals


## Installation

0. Download [the latest release here](https://github.com/ddlsmurf/hs._dtc.global/releases/latest).
1. Extract the downloaded archive
2. Copy the `hs/_dtc/global` directory to `~/.hammerspoon/hs/_dtc/global` (create folders as required)
3. Reload your Hammerspoon configuration or restart Hammerspoon

## Uninstallation

Just delete `~/.hammerspoon/hs/_dtc/global`.

## Quick Start

```lua
local global = require("hs._dtc.global")

-- Regular storage (not secure, can be swapped to disk)
global.set("myKey", "myValue")
global.set("myTable", {foo = "bar", baz = 123})
print(global.get("myKey"))  -- "myValue"
print(hs.inspect(global.get("myTable")))  -- {baz = 123, foo = "bar"}
print(global.containsKey("myKey"))  -- true
print(global.count())  -- 2
global.remove("myKey")
global.removeAll()

-- These will raise errors (invalid types):
-- global.set("func", function() end)  -- ERROR: cannot store functions
-- global.set("meta", setmetatable({}, {}))  -- ERROR: cannot store tables with metatables

-- Unswappable storage (secure, mlock'd memory, strings only)
global.unswappableSet("apiKey", "secret-api-key-value")
global.unswappableSet("password", "super-secret-password")
print(global.unswappableGet("apiKey"))  -- "secret-api-key-value"
print(global.unswappableContainsKey("password"))  -- true
print(global.unswappableCount())  -- 2
global.unswappableRemove("apiKey")
global.unswappableRemoveAll()  -- Securely wipes all data
```

## API Reference

Up to date reference in the console: `help.hs._dtc.global`

## Features

### Regular Storage

- Stores simple Lua values (strings, numbers, simple tables, booleans) as NSObject instances
- Thread-safe access with pthread read-write locks
- Values can be swapped to disk by the OS
- Not suitable for sensitive data
- **Storage persists across Hammerspoon configuration reloads** (same process)
- **CANNOT store**: functions, closures, userdata, threads, or tables with metatables
- These types contain Lua state references that become invalid after reload
- Attempting to store invalid types will raise an error

### Unswappable Storage

- Stores string values in mlock'd memory that cannot be swapped to disk
- Memory is securely wiped (zeroed) when values are removed
- Automatic cleanup on process exit
- Thread-safe access
- Suitable for sensitive data like passwords, API keys, tokens
- Only supports string values

### Warning

The unswappable storage uses `mlock()` to prevent memory from being swapped to disk, but:
- Retrieved values are copies in regular (swappable) memory
- For maximum security, minimize the lifetime of retrieved sensitive values
- This is not a complete security solution - use appropriate security practices

## Disclaimer

THIS SOFTWARE IS PROVIDED "AS IS" WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

The author(s) of this software are not responsible for any use or misuse of this code, including but not limited to data loss, security breaches, or any other damages that may result from its use. Users are solely responsible for ensuring this software meets their security requirements and for any consequences of its deployment.

## Building from Source

### Requirements

- Hammerspoon installed in `/Applications` (or set `HS_APPLICATION` environment
  variable - spaces in the path are not supported)
- macOS 10.13 or later
- Xcode Command Line Tools

### Compilation

```bash
make clean
make docs # Optional. Requires the `hs` cli, and Hammerspoon to be running with ipc
make all

# Install to ~/.hammerspoon
make install

# Or install to custom location
PREFIX=/custom/path make install

# Remove:
#[PREFIX=/custom/path] make uninstall
```

## License

MIT license.

## Credits

- [Hammerspoon](https://www.hammerspoon.org/) - macOS automation framework
