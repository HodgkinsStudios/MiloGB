# MiloGB — Pure x86-64 ASM Original Game Boy (DMG) Emulator (v0.1.0)
# GNU as and ld; Linux x86-64 syscalls without a libc dependency.

AS       := as
LD       := ld
BUILD    := build

CORE_SRC := core/core.s core/cpu.s core/mmu.s core/ppu.s core/apu.s core/timer.s core/joypad.s
CORE_OBJ := $(patsubst core/%.s,$(BUILD)/core_%.o,$(CORE_SRC))
CORE_LIB := $(BUILD)/libmilogb.so

FRONT_OBJ := $(BUILD)/frontend_main.o
FRONT_BIN := $(BUILD)/milogb

UI_SRC := frontend/ui/draw.s frontend/ui/romlist.s frontend/ui/x11.s frontend/ui/tty.s frontend/ui/audio.s frontend/ui/features.s frontend/ui/input_cfg.s frontend/ui/ui_theme.s frontend/ui/ui_main.s
UI_OBJ := $(patsubst frontend/ui/%.s,$(BUILD)/ui_%.o,$(UI_SRC))
UI_BIN := $(BUILD)/milogb-ui

DYN_LINKER := /lib64/ld-linux-x86-64.so.2

.PHONY: all core frontend ui test clean

all: core frontend ui

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/core_%.o: core/%.s core/defs.inc | $(BUILD)
	$(AS) --64 -o $@ $<

core: $(CORE_LIB)
$(CORE_LIB): $(CORE_OBJ)
	$(LD) -shared -soname libmilogb.so -z noexecstack -o $@ $(CORE_OBJ)

$(FRONT_OBJ): frontend/main.s core/defs.inc | $(BUILD)
	$(AS) --64 -o $@ $<

frontend: $(FRONT_BIN)
$(FRONT_BIN): $(FRONT_OBJ) $(CORE_LIB)
	$(LD) -dynamic-linker $(DYN_LINKER) -z noexecstack -L$(BUILD) -rpath '$$ORIGIN' -o $@ $(FRONT_OBJ) -lmilogb

$(BUILD)/ui_%.o: frontend/ui/%.s frontend/ui/ui_defs.inc core/defs.inc | $(BUILD)
	$(AS) --64 -o $@ $<

ui: $(UI_BIN)
$(UI_BIN): $(UI_OBJ) $(CORE_LIB)
	$(LD) -dynamic-linker $(DYN_LINKER) -z noexecstack -L$(BUILD) -rpath '$$ORIGIN' -o $@ $(UI_OBJ) -lmilogb

test: all
	python3 tests/make_test_rom.py $(BUILD)/test_rom.gb
	@echo "=== Dynamic dependencies check (only libmilogb.so expected, zero libc) ==="
	readelf -d $(CORE_LIB) | grep -E 'NEEDED' || echo "  (0 NEEDED entries in libmilogb.so)"
	readelf -d $(FRONT_BIN) | grep -E 'NEEDED|RUNPATH'
	readelf -d $(UI_BIN) | grep -E 'NEEDED|RUNPATH'
	@echo "=== --version ==="
	./$(FRONT_BIN) --version
	@echo "=== Running 5 frames + PGM + WAV + joypad ==="
	./$(FRONT_BIN) --frames 5 --keys 0xFE --dump-fb $(BUILD)/test_frame.pgm --dump-wav $(BUILD)/test_audio.wav $(BUILD)/test_rom.gb
	@python3 -c 'd=open("$(BUILD)/test_frame.pgm","rb").read(); _,px=d.split(b"\n255\n",1); print(f"PGM verified: {len(px)} px, shades={sorted(set(px))}")'
	@python3 -c 'import struct; d=open("$(BUILD)/test_audio.wav","rb").read(); assert d[:4]==b"RIFF" and d[8:12]==b"WAVE"; s=struct.unpack("<"+"h"*((len(d)-44)//2), d[44:]); print(f"WAV verified: {len(s)} samples, min={min(s)}, max={max(s)}, nonzero={sum(1 for x in s if x!=0)}")'

clean:
	rm -rf $(BUILD)
