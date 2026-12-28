# Applies DBS Connect branding to the RustDesk 1.5.5 source in ..\client.
# Idempotent: safe to run again. Role is chosen at build time with cargo features:
#   --features flutter,dbs-connect-end-user     -> "DBS Connect" (incoming only, accept by click)
#   --features flutter,dbs-connect-technician   -> "DBS Connect Technician" (outgoing only)
import os, sys, shutil, re

DBS_DIR = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(DBS_DIR)
CLIENT = ROOT
BRAND = os.path.join(DBS_DIR, "branding")
role = sys.argv[1] if len(sys.argv) > 1 else "end-user"
if role not in ("end-user", "technician"):
    sys.exit("role must be end-user or technician")

def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()

def write(p, s):
    with open(p, "w", encoding="utf-8", newline="") as f:
        f.write(s)

def replace_once(path, old, new, marker=None):
    s = read(path)
    if (marker or new) in s:
        return "already"
    if old not in s:
        raise SystemExit("pattern not found in %s: %r" % (path, old[:80]))
    write(path, s.replace(old, new, 1))
    return "changed"

log = []

# 1. Default app name and placeholder server, compiled in so every process
#    (including the Windows service) sees them before any config is read.
cfg = os.path.join(CLIENT, "libs", "hbb_common", "src", "config.rs")
log.append(("app name default", replace_once(
    cfg,
    'pub static ref APP_NAME: RwLock<String> = RwLock::new("RustDesk".to_owned());',
    'pub static ref APP_NAME: RwLock<String> = RwLock::new(if cfg!(feature = "dbs-connect-technician") { "DBS Connect Technician".to_owned() } else { "DBS Connect".to_owned() });',
)))
hbb_toml = os.path.join(CLIENT, "libs", "hbb_common", "Cargo.toml")
s = read(hbb_toml)
if "dbs-connect-technician" not in s:
    s = s.replace("[features]\ndefault = []\n", "[features]\ndefault = []\ndbs-connect-technician = []\n", 1)
    write(hbb_toml, s)
    log.append(("hbb_common feature", "changed"))
# Server defaults: regex-based so they apply regardless of the current value
# (upstream empty, .invalid placeholder, or already correct). Test server while
# LAN testing; switch to connect.dbs360.co.za for production later.
DBS_SERVER = "192.168.1.250"
DBS_KEY = "nAorjTEXymCc+72KoODc0doiUmIIPhvN7z8a+fPZQ3w="
_src = read(cfg)
_new = re.sub(
    r'pub static ref PROD_RENDEZVOUS_SERVER: RwLock<String> = RwLock::new\("[^"]*"\.to_owned\(\)\);',
    'pub static ref PROD_RENDEZVOUS_SERVER: RwLock<String> = RwLock::new("%s".to_owned());' % DBS_SERVER,
    _src,
)
_new = re.sub(
    r'pub const RS_PUB_KEY: &str = "[^"]*";',
    'pub const RS_PUB_KEY: &str = "%s";' % DBS_KEY,
    _new,
)
if _new != _src:
    write(cfg, _new)
    log.append(("server + key", "changed"))
else:
    log.append(("server + key", "already"))

# 2. Cargo features on the client.
toml = os.path.join(CLIENT, "Cargo.toml")
s = read(toml)
if "dbs-connect-end-user" not in s:
    s = s.replace('[features]\ninline = []\n', '[features]\ninline = []\n# DBS Connect roles. Pick exactly one when building.\ndbs-connect-end-user = []\ndbs-connect-technician = ["hbb_common/dbs-connect-technician"]\n', 1)
    write(toml, s)
    log.append(("client features", "changed"))
log.append(("winres product", replace_once(toml, 'ProductName = "RustDesk"\nFileDescription = "RustDesk Remote Desktop"\nOriginalFilename = "rustdesk.exe"',
    'ProductName = "DBS Connect"\nFileDescription = "DBS Connect Remote Support"\nOriginalFilename = "DBSConnect.exe"')))

# 3. Role profile module.
mod_src = r'''//! DBS Connect role profile.
//!
//! Applied at process start, before the custom client config is read.
//! The role is fixed at build time by a cargo feature:
//!   dbs-connect-end-user   : incoming connections only; sessions are accepted by click.
//!   dbs-connect-technician : outgoing connections only.
//! No server address or key is set here. See PROD_RENDEZVOUS_SERVER in hbb_common.

use hbb_common::config;

pub fn apply() {
    #[cfg(feature = "dbs-connect-end-user")]
    {
        config::HARD_SETTINGS
            .write()
            .unwrap()
            .insert("conn-type".to_owned(), "incoming".to_owned());
        // Click approval: the person at the computer must press Accept.
        // A password alone cannot start the session.
        config::OVERWRITE_SETTINGS
            .write()
            .unwrap()
            .insert("approve-mode".to_owned(), "click".to_owned());
    }
    #[cfg(feature = "dbs-connect-technician")]
    {
        config::HARD_SETTINGS
            .write()
            .unwrap()
            .insert("conn-type".to_owned(), "outgoing".to_owned());
    }
}
'''
write(os.path.join(CLIENT, "src", "dbs_connect.rs"), mod_src)
lib = os.path.join(CLIENT, "src", "lib.rs")
s = read(lib)
if "mod dbs_connect;" not in s:
    s = s.replace("pub mod common;\n", "pub mod common;\nmod dbs_connect;\n", 1)
    write(lib, s)
    log.append(("lib.rs module", "changed"))

common = os.path.join(CLIENT, "src", "common.rs")
log.append(("apply profile", replace_once(
    common,
    "pub fn load_custom_client() {\n",
    "pub fn load_custom_client() {\n    crate::dbs_connect::apply();\n",
)))

# 4. Hardcoded window title in the Flutter tab bar.
tab = os.path.join(CLIENT, "flutter", "lib", "desktop", "widgets", "tabbar_widget.dart")
log.append(("tab title", replace_once(tab, 'child: const Text(\n                              "RustDesk",', 'child: Text(\n                              bind.mainGetAppNameSync(),')))

# 5. Role-specific names and icons.
end_user = role == "end-user"
display = "DBS Connect" if end_user else "DBS Connect Technician"
binary = "DBSConnect" if end_user else "DBSConnectTechnician"
bundle = "za.co.dbstech.dbsconnect" if end_user else "za.co.dbstech.dbsconnect.technician"
icons = os.path.join(BRAND, role)

rc = os.path.join(CLIENT, "flutter", "windows", "runner", "Runner.rc")
s = read(rc)
s = re.sub(r'VALUE "FileDescription", "[^"]*"', 'VALUE "FileDescription", "%s"' % display, s)

s = re.sub(r'VALUE "ProductName", "[^"]*"', 'VALUE "ProductName", "%s"' % display, s)
s = re.sub(r'VALUE "InternalName", "[^"]*"', 'VALUE "InternalName", "%s"' % binary, s)
s = re.sub(r'VALUE "OriginalFilename", "[^"]*"', 'VALUE "OriginalFilename", "%s.exe"' % binary, s)
write(rc, s)

cmake = os.path.join(CLIENT, "flutter", "windows", "CMakeLists.txt")
s = read(cmake)
s = re.sub(r'set\(BINARY_NAME "[^"]*"\)', 'set(BINARY_NAME "%s")' % binary, s)
write(cmake, s)

maincpp = os.path.join(CLIENT, "flutter", "windows", "runner", "main.cpp")
s = read(maincpp)
s = s.replace('std::wstring app_name = L"RustDesk";', 'std::wstring app_name = L"%s";' % display)
write(maincpp, s)

xc = os.path.join(CLIENT, "flutter", "macos", "Runner", "Configs", "AppInfo.xcconfig")
s = read(xc)
s = re.sub(r'PRODUCT_NAME = .*', 'PRODUCT_NAME = %s' % display, s)
s = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = .*', 'PRODUCT_BUNDLE_IDENTIFIER = %s' % bundle, s)
write(xc, s)

plist = os.path.join(CLIENT, "flutter", "macos", "Runner", "Info.plist")
s = read(plist)
s = s.replace("<string>com.carriez.rustdesk</string>", "<string>%s</string>" % bundle)
s = s.replace("<string>rustdesk</string>", "<string>%s</string>" % binary.lower())
write(plist, s)

for name in ("32x32.png", "64x64.png", "128x128.png", "128x128@2x.png", "icon.png", "icon.ico", "mac-icon.png", "tray-icon.ico"):
    shutil.copyfile(os.path.join(icons, name), os.path.join(CLIENT, "res", name))
shutil.copyfile(os.path.join(icons, "icon.ico"), os.path.join(CLIENT, "flutter", "windows", "runner", "resources", "app_icon.ico"))
shutil.copyfile(os.path.join(icons, "AppIcon.icns"), os.path.join(CLIENT, "flutter", "macos", "Runner", "AppIcon.icns"))

for item in log:
    print("%s: %s" % item)
print("role applied:", role, "->", display, binary, bundle)
