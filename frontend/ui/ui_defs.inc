# MiloGB Interactive UI — Shared Constants & State Struct Layout (x86-64 GAS Intel)
# Styled after MiloSMS Desktop UI (Dark/Light themes, cascading menus, modals)
# Zero dependencies: pure Linux x86-64 syscall numbers & X11 wire protocol constants.

# ------------------------------------------------------------------------------
# Linux x86-64 Syscall Numbers (beyond core/defs.inc)
# ------------------------------------------------------------------------------
.equ SYS_POLL,             7
.equ SYS_IOCTL,            16
.equ SYS_SOCKET,           41
.equ SYS_CONNECT,          42
.equ SYS_FCNTL,            72
.equ SYS_MKDIR,            83
.equ SYS_CLOCK_GETTIME,    228
.equ SYS_CLOCK_NANOSLEEP,  230

.equ AF_UNIX,              1
.equ SOCK_STREAM,          1
.equ SOCK_NONBLOCK,        0x800
.equ O_RDWR,               2
.equ O_DIRECTORY,          0x10000
.equ O_NONBLOCK,           0x800
.equ F_GETFL,              3
.equ F_SETFL,              4
.equ POLLIN,               0x0001
.equ MKDIR_MODE_755,       0755

.equ STDIN,                0
.equ STDOUT,               1
.equ STDERR,               2

.equ CLOCK_MONOTONIC,      1
.equ TIMER_ABSTIME,        1

# Linux termios ioctls
.equ TCGETS,               0x5401
.equ TCSETS,               0x5402
.equ ICANON,               0x0002
.equ ECHO,                 0x0008
.equ ISIG,                 0x0001
.equ VMIN,                 6
.equ VTIME,                5

# OSS /dev/dsp ioctls
.equ SNDCTL_DSP_RESET,     0x00005000
.equ SNDCTL_DSP_SETFRAGMENT,0xC004500A
.equ SNDCTL_DSP_GETODELAY,  0x80045017
.equ SNDCTL_DSP_SETFMT,    0xC0045005
.equ SNDCTL_DSP_CHANNELS,  0xC0045006
.equ SNDCTL_DSP_SPEED,     0xC0045002
.equ AFMT_S16_LE,          0x00000010

# Frame pacing: 4194304 / 70224 = 59.7275 Hz -> 16,742,706 ns
.equ FRAME_PERIOD_NS,      16742706
.equ TRANS_IDLE,            0
.equ TRANS_NORMAL,          1
.equ TRANS_FAST,            2
.equ TRANS_REVERSE,         3
.equ TRANS_HALF,            4
.equ TRANS_QUARTER,         5
.equ INPUT_BIND_COUNT,      12
.equ HOT_REWIND,            1
.equ HOT_FAST,              2
.equ HOT_SAVE,              4
.equ HOT_LOAD,              8

# ------------------------------------------------------------------------------
# UI Modes & Desktop Chrome
# ------------------------------------------------------------------------------
.equ UI_MODE_WELCOME,      0
.equ UI_MODE_PLAYING,      1
.equ UI_MODE_PAUSE,        2
.equ UI_MODE_PATH_ENTRY,      3
.equ UI_MODE_SHORTCUTS,    4
.equ UI_MODE_ABOUT,        5
.equ UI_MODE_INPUT_CFG,    6

.equ UI_BACKEND_AUTO,      0
.equ UI_BACKEND_X11,       1
.equ UI_BACKEND_TTY,       2

.equ UI_MAX_SCALE,         4
.equ UI_FULLSCREEN_SCALE,  8
.equ UI_MENU_BAR_H,        32
.equ UI_STATUS_H,          28
.equ UI_BASE_W,            640
.equ UI_BASE_H,            512
.equ UI_FB_MAX_W,          1920
.equ UI_FB_MAX_H,          1200
.equ UI_FB_MAX_BYTES,      (UI_FB_MAX_W * UI_FB_MAX_H * 4)   # 9,216,000

# Top Menu Bar Button Geometry (5 menus: File, Config, Emulation, View, Help)
.equ M0_X,                 6
.equ M0_W,                 48    # File
.equ M1_X,                 56
.equ M1_W,                 64    # Config
.equ M2_X,                 122
.equ M2_W,                 90    # Emulation
.equ M3_X,                 214
.equ M3_W,                 50    # View
.equ M4_X,                 266
.equ M4_W,                 50    # Help
.equ DD_ITEM_H,            26
.equ DD_W,                 248
.equ SUB_W,                140

# Welcome Screen "Open ROM..." Button Geometry
.equ WBTN_X,               238
.equ WBTN_Y,               272
.equ WBTN_W,               164
.equ WBTN_H,               36

# Current cartridge display name length
.equ UI_ROM_NAME_LEN,      128

# ------------------------------------------------------------------------------
# UI active-low binding masks (rotate nibbles at the core API boundary)
# ------------------------------------------------------------------------------
.equ JOY_RIGHT,            0x01
.equ JOY_LEFT,             0x02
.equ JOY_UP,               0x04
.equ JOY_DOWN,             0x08
.equ JOY_A,                0x10
.equ JOY_B,                0x20
.equ JOY_SELECT,           0x40
.equ JOY_START,            0x80

# ------------------------------------------------------------------------------
# UI Action Bits (returned by ui_x11_poll_events / ui_tty_poll_events)
# ------------------------------------------------------------------------------
.equ UI_ACT_QUIT,          0x0001
.equ UI_ACT_MENU,          0x0002   # Esc (close modal / toggle fullscreen)
.equ UI_ACT_CONFIRM,       0x0004
.equ UI_ACT_UP,            0x0008
.equ UI_ACT_DOWN,          0x0010
.equ UI_ACT_LEFT,          0x0020
.equ UI_ACT_RIGHT,         0x0040
.equ UI_ACT_PALETTE,       0x0080
.equ UI_ACT_PAUSE,         0x0100   # F5
.equ UI_ACT_MUTE,          0x0200
.equ UI_ACT_RESET,         0x0400
.equ UI_ACT_SAVE,          0x0800
.equ UI_ACT_LOAD,          0x1000
.equ UI_ACT_SHOT,          0x2000
.equ UI_ACT_OPEN_ROM,      0x4000
.equ UI_ACT_CLICK,         0x8000
.equ UI_ACT_MENU_TOGGLE,   0x20000
.equ UI_ACT_ANY_KEY,       0x40000

# ------------------------------------------------------------------------------
# Menu Command IDs (1..99 direct actions, 100+ cascading submenu groups)
# ------------------------------------------------------------------------------
.equ CMD_NONE,             0
# File
.equ CMD_OPEN_ROM,         1
.equ CMD_RESET,            2
.equ CMD_QUIT,             3
# Config
.equ CMD_INPUT_CFG,        5
# Emulation
.equ CMD_MUTE,             10
.equ CMD_PAUSE,            11
.equ CMD_SAVE_STATE,       12
.equ CMD_LOAD_STATE,       13
.equ CMD_SUB_SLOT,         100   # submenu: Save State Slot
.equ CMD_SUB_SPEED,        101   # submenu: Speed
.equ CMD_SLOT1,            14
.equ CMD_SLOT2,            15
.equ CMD_SLOT3,            16
.equ CMD_SLOT4,            17
.equ CMD_SLOT5,            18
.equ CMD_SPD100,           19
.equ CMD_SPD50,            20
.equ CMD_SPD25,            21
# View
.equ CMD_STATUS_BAR,       30
.equ CMD_THEME_DARK,       31
.equ CMD_THEME_LIGHT,      32
.equ CMD_WINDOWED,         33
.equ CMD_FULLSCREEN,       34
.equ CMD_SCREENSHOT,       35
# Help
.equ CMD_SHORTCUTS,        70
.equ CMD_ABOUT,            71

# ------------------------------------------------------------------------------
# UI Runtime State Struct (BSS) — fixed offsets
# ------------------------------------------------------------------------------
.equ UI_GB,                0x0000  # MiloGB*
.equ UI_ROM_PTR,           0x0008  # mmap'd ROM ptr
.equ UI_ROM_SIZE,          0x0010  # ROM byte length
.equ UI_BACKEND,           0x0018  # 1=X11, 2=TTY
.equ UI_MODE,              0x001C  # UI_MODE_*
.equ UI_SCALE,             0x0020  # 1..4
.equ UI_PALETTE,           0x0024  # 0..3
.equ UI_MUTED,             0x0028  # 0/1
.equ UI_RUNNING,           0x002C  # 1 while main loop runs
.equ UI_JOYPAD,            0x0030  # uint8 active-low mask
.equ UI_FPS,               0x0044  # measured FPS
.equ UI_FRAME_CNT,         0x0048  # frames since last FPS tick
.equ UI_FPS_START_NS,      0x0050  # uint64 monotonic ns
.equ UI_NEXT_FRAME_SEC,    0x0058  # timespec.tv_sec
.equ UI_NEXT_FRAME_NSEC,   0x0060  # timespec.tv_nsec
.equ UI_AUDIO_FD,          0x0068  # int32 (-1 if disabled/unavailable)
.equ UI_X11_FD,            0x006C  # int32 (-1 if closed)
.equ UI_X11_WID,           0x0070  # uint32 window ID
.equ UI_X11_GC,            0x0074  # uint32 GC ID
.equ UI_X11_ROOT,          0x0078  # uint32 root window ID
.equ UI_X11_VISUAL,        0x007C  # uint32 visual ID
.equ UI_X11_DEPTH,         0x0080  # uint8 depth
.equ UI_X11_PAD,           0x0084  # uint32 scratch
.equ UI_X11_ID_BASE,       0x0088  # uint32 resource_id_base
.equ UI_X11_MAXREQ,        0x008C  # uint32 max request bytes
.equ UI_X11_PROTO_WM,      0x0090  # uint32 WM_PROTOCOLS atom
.equ UI_X11_DEL_WIN,       0x0094  # uint32 WM_DELETE_WINDOW atom
.equ UI_X11_WIN_W,         0x0098  # uint32 current window width
.equ UI_X11_WIN_H,         0x009C  # uint32 current window height
.equ UI_TTY_ACTIVE,        0x00A0  # uint8 1 if termios modified
.equ UI_TTY_ORIG_TERMIOS,  0x00A4  # 60 bytes saved termios
.equ UI_WIN_W,             0x00E4  # uint32 active backbuffer width
.equ UI_WIN_H,             0x00E8  # uint32 active backbuffer height
.equ UI_CUR_ROM_NAME,      0x0200  # 128 bytes current ROM display name
.equ UI_PATH_BUF,          0x0280  # 512 bytes scratch full path buffer
.equ UI_DISPLAY_ENV,       0x0480  # 64 bytes DISPLAY value
.equ UI_NO_AUDIO,          0x04C0  # uint8 1 if --no-audio
.equ UI_HEADLESS_LIMIT,    0x04C4  # uint32 (0 = unlimited)
.equ UI_DUMP_UI_PATH,      0x04C8  # 256 bytes optional PPM dump path
.equ UI_TOTAL_FRAMES,      0x05C8  # uint32 total presentations
.equ UI_XAUTH_PATH,        0x05D0  # 256 bytes XAUTHORITY path
.equ UI_HOME_ENV,          0x06D0  # 128 bytes HOME path

# Desktop UI & feature fields
.equ UI_ROM_LOADED,        0x0750  # uint8 1 if a ROM is loaded
.equ UI_THEME,             0x0751  # uint8 0=Dark, 1=Light
.equ UI_SHOW_STATUS,       0x0752  # uint8 1=show bottom status bar
.equ UI_FULLSCREEN,        0x0753  # uint8 0=Windowed (default), 1=Fullscreen
.equ UI_SAVE_SLOT,         0x0754  # uint32 1..5
.equ UI_SPEED,             0x0758  # uint32 25, 50, 100
.equ UI_FF_HELD,           0x075C  # uint8 1 while T fast-forward held
.equ UI_OPEN_MENU,         0x0760  # int32 -1=none, 0..4=open dropdown
.equ UI_HOVER_MENU,        0x0764  # int32 -1=none, 0..4=hovered menu
.equ UI_HOVER_ITEM,        0x0768  # int32 -1=none, 0..N=hovered dropdown item
.equ UI_MOUSE_X,           0x076C  # int32
.equ UI_MOUSE_Y,           0x0770  # int32
.equ UI_MOUSE_CLICK,       0x0774  # uint8 1 on fresh click
.equ UI_SHOT_COUNTER,      0x0784  # uint32
.equ UI_SPEED_ACC,         0x0788  # uint32 accumulator for 25/50% speed
.equ UI_TOAST_FRAMES,      0x078C  # uint32 remaining frames to show toast
.equ UI_OPEN_SUB,          0x0790  # int32 -1=none, 100=Slot, 101=Speed
.equ UI_HOVER_SUB,         0x0794  # int32 -1=none, 0..N hovered submenu item
.equ UI_TOAST_BUF,         0x0798  # 64 bytes toast message text
.equ UI_PREV_MODE,         0x07D8  # uint32 mode to return to when closing modal
.equ UI_X11_NET_WM_STATE,  0x07DC  # uint32 _NET_WM_STATE atom
.equ UI_X11_NET_FS,        0x07E0  # uint32 _NET_WM_STATE_FULLSCREEN atom
.equ UI_LAST_KEYCODE,      0x07E4  # uint32 last pressed evdev keycode
.equ UI_PAD_FD,            0x07E8  # int32 /dev/input/jsN fd (-1 if none)
.equ UI_PAD_ACTIVE,        0x07EC  # uint8 1 if gamepad connected
.equ UI_ACTIVE_DEV,        0x07ED  # uint8 0=KBD, 1=PAD (auto-switched)
.equ UI_INPUT_TAB,         0x07EE  # uint8 0=Keyboard, 1=Gamepad
.equ UI_INPUT_WAIT,        0x07EF  # uint8 1 while waiting for key/btn capture
.equ UI_INPUT_SEL,         0x07F0  # uint32 selected row 0..7
.equ UI_PAD_JOYPAD,        0x07F4  # uint8 active-low gamepad mask
.equ UI_KBD_JOYPAD,        0x07F5  # uint8 active-low keyboard mask
.equ UI_DATA_DIR,          0x0800  # 256 bytes "$HOME/.local/share/HodgkinsStudios/MiloGB"
.equ UI_KBD_HOT,           0x0900  # keyboard held hotkey bits
.equ UI_PAD_HOT,           0x0901  # gamepad held hotkey bits
.equ UI_RW_HELD,           0x0902
.equ UI_TRANSPORT,         0x0903  # actual selected transport mode
.equ UI_AUDIO_STALL,       0x0904  # automatic pause does not discard queued audio
.equ UI_FRAME_PERIOD,      0x0908  # current deadline increment ns
.equ UI_PACE_CHANGED,      0x0910
.equ UI_PAD_ACTIONS,       0x0914
.equ UI_LAST_RELEASE_CODE,0x0918
.equ UI_LAST_RELEASE_TIME,0x091C
.equ UI_REPEAT_KEY,        0x0920
.equ UI_MON_W,             0x0924
.equ UI_MON_H,             0x0928
.equ UI_SCALE_EXPLICIT,    0x092C
.equ UI_ENV_PTR,           0x0930
.equ UI_PATH_LEN,          0x0938
.equ UI_DRAW_VIEWPORT,     0x0940
.equ UI_VP_X,              0x0944
.equ UI_VP_Y,              0x0948
.equ UI_VP_W,              0x094C
.equ UI_VP_H,              0x0950
.equ UI_XCACHE_VALID,      0x0954
.equ UI_XCACHE_THEME,      0x0955
.equ UI_XCACHE_STATUS,     0x0956
.equ UI_XCACHE_RECT,       0x0958
.equ UI_XCACHE_DIMENSIONS, 0x0968
.equ UI_EXIT_CODE,         0x0970
.equ UI_PERIOD_FRAC,      0x0974  # fractional ns remainder (1/1024 ns)
.equ UI_STATE_SIZE,        0x0978
