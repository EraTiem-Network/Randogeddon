package main

import (
	"bytes"
	"debug/pe"
	"encoding/binary"
	"errors"
	"io/fs"
	"os"
	"path/filepath"
	"testing"
)

// icoPicture is a picture as the .ico's own directory names it, read here apart from parseICO.
type icoPicture struct {
	fields []byte // width, height, colours, reserved, planes and bits: the group's entry repeats them
	data   []byte
}

func readICO(t *testing.T, path string) []icoPicture {
	t.Helper()
	b, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	le := binary.LittleEndian
	var out []icoPicture
	for i := range int(le.Uint16(b[4:])) {
		e := b[6+16*i : 6+16*(i+1)]
		size, at := le.Uint32(e[8:]), le.Uint32(e[12:])
		out = append(out, icoPicture{e[:8], b[at : at+size]})
	}
	return out
}

// find is where the entry for [id] of the directory at data[dir:] points: a subdirectory or a data entry, as
// [subdirectory] expects. A directory's entries must ascend (Windows searches them by halves).
func find(t *testing.T, data []byte, dir int, id uint32, subdirectory bool) int {
	t.Helper()
	le := binary.LittleEndian
	entries := int(le.Uint16(data[dir+12:])) + int(le.Uint16(data[dir+14:]))
	found := -1
	for i := range entries {
		e := dir + 16 + 8*i
		if i > 0 && le.Uint32(data[e:]) <= le.Uint32(data[e-8:]) {
			t.Errorf("the directory at %d doesn't ascend", dir)
		}
		if le.Uint32(data[e:]) == id {
			to := le.Uint32(data[e+4:])
			if (to&(1<<31) != 0) != subdirectory {
				t.Fatalf("the entry %d at %d points at a subdirectory: %v, expected %v", id, e, !subdirectory, subdirectory)
			}
			found = int(to &^ (1 << 31))
		}
	}
	if found < 0 {
		t.Fatalf("no entry %d in the directory at %d", id, dir)
	}
	return found
}

func TestIconObject(t *testing.T) {
	pictures := readICO(t, "randogeddon.ico")
	if len(pictures) != 6 {
		t.Fatalf("randogeddon.ico has %d pictures, expected 6 (16 to 256 px)", len(pictures))
	}
	le := binary.LittleEndian
	for arch, want := range map[string]struct{ machine, reloc uint16 }{
		"amd64": {0x8664, 3}, // IMAGE_REL_AMD64_ADDR32NB
		"arm64": {0xaa64, 2}, // IMAGE_REL_ARM64_ADDR32NB
	} {
		t.Run(arch, func(t *testing.T) {
			out := filepath.Join(t.TempDir(), "rsrc_windows_"+arch+".syso")
			if err := run([]string{"randogeddon.ico", arch, out}); err != nil {
				t.Fatal(err)
			}
			f, err := pe.Open(out)
			if err != nil {
				t.Fatal(err)
			}
			defer f.Close()
			if f.Machine != want.machine {
				t.Errorf("machine %#x, expected %#x", f.Machine, want.machine)
			}
			if len(f.Sections) != 1 || f.Sections[0].Name != ".rsrc" {
				t.Fatalf("sections %v, expected only .rsrc", f.Sections)
			}
			s := f.Sections[0]
			if s.Characteristics != 0x40000040 {
				t.Errorf("section characteristics %#x, expected initialised read-only data", s.Characteristics)
			}
			data, err := s.Data()
			if err != nil {
				t.Fatal(err)
			}
			if len(data) != int(s.Size) || len(data)%8 != 0 {
				t.Errorf("section of %d bytes, %d read", s.Size, len(data))
			}
			if len(f.Symbols) != 1 || f.Symbols[0].Name != ".rsrc" || f.Symbols[0].SectionNumber != 1 ||
				f.Symbols[0].StorageClass != 3 {
				t.Fatalf("symbols %+v, expected the section's own", f.Symbols)
			}
			relocated := map[uint32]bool{}
			for _, r := range s.Relocs {
				if r.Type != want.reloc || r.SymbolTableIndex != 0 {
					t.Errorf("relocation %+v, expected type %d against the section's symbol", r, want.reloc)
				}
				relocated[r.VirtualAddress] = true
			}
			if len(s.Relocs) != len(pictures)+1 || len(relocated) != len(s.Relocs) {
				t.Errorf("%d relocations at %d places, expected one for each of %d resources", len(s.Relocs),
					len(relocated), len(pictures)+1)
			}

			// lookup walks the directory by type, ID and language to a data entry, which must have a relocation, and
			// answers its data
			lookup := func(typ, id uint32) []byte {
				t.Helper()
				entry := find(t, data, find(t, data, find(t, data, 0, typ, true), id, true), 0x0409, false)
				if !relocated[uint32(entry)] {
					t.Errorf("the data entry of type %d, ID %d has no relocation", typ, id)
				}
				at, size := le.Uint32(data[entry:]), le.Uint32(data[entry+4:])
				if at%8 != 0 || uint64(at)+uint64(size) > uint64(len(data)) {
					t.Fatalf("the data of type %d, ID %d at %d (%d bytes) in a section of %d", typ, id, at, size, len(data))
				}
				return data[at : at+size]
			}
			if n := le.Uint16(data[14:]); n != 2 {
				t.Errorf("%d resource types, expected RT_ICON and RT_GROUP_ICON", n)
			}
			group := lookup(14, 1)
			if len(group) != 6+14*len(pictures) || le.Uint16(group[0:]) != 0 || le.Uint16(group[2:]) != 1 ||
				int(le.Uint16(group[4:])) != len(pictures) {
				t.Fatalf("the group's head % x (%d bytes), expected an icon group of %d", group[:min(6, len(group))],
					len(group), len(pictures))
			}
			ids := map[uint16]bool{}
			for i, p := range pictures {
				g := group[6+14*i : 6+14*(i+1)]
				if !bytes.Equal(g[:8], p.fields) {
					t.Errorf("group entry %d is % x, expected % x as in the .ico", i, g[:8], p.fields)
				}
				if int(le.Uint32(g[8:])) != len(p.data) {
					t.Errorf("group entry %d names %d bytes, expected %d", i, le.Uint32(g[8:]), len(p.data))
				}
				id := le.Uint16(g[12:])
				ids[id] = true
				if got := lookup(3, uint32(id)); !bytes.Equal(got, p.data) {
					t.Errorf("picture %d (ID %d): %d bytes unlike the .ico's %d", i, id, len(got), len(p.data))
				}
			}
			if len(ids) != len(pictures) {
				t.Errorf("the group names %d different pictures, expected %d", len(ids), len(pictures))
			}
		})
	}
}

func TestRefusals(t *testing.T) {
	dir := t.TempDir()
	out := filepath.Join(dir, "out.syso")
	write := func(name string, b []byte) string {
		path := filepath.Join(dir, name)
		if err := os.WriteFile(path, b, 0o644); err != nil {
			t.Fatal(err)
		}
		return path
	}
	ico, err := os.ReadFile("randogeddon.ico")
	if err != nil {
		t.Fatal(err)
	}
	// One picture in the directory, its bytes cut off
	outside := append([]byte{0, 0, 1, 0, 1, 0}, ico[6:22]...)
	for name, args := range map[string][]string{
		"too few arguments":    {"randogeddon.ico", "amd64"},
		"not a Windows target": {"randogeddon.ico", "386", out},
		"no such file":         {filepath.Join(dir, "none.ico"), "amd64", out},
		"not an .ico":          {write("not.ico", []byte("not an icon")), "amd64", out},
		"directory cut off":    {write("cut.ico", ico[:20]), "amd64", out},
		"picture outside":      {write("outside.ico", outside), "amd64", out},
		"no picture":           {write("empty.ico", []byte{0, 0, 1, 0, 0, 0}), "amd64", out},
		"a cursor":             {write("cursor.cur", append([]byte{0, 0, 2, 0}, ico[4:]...)), "amd64", out},
	} {
		if err := run(args); err == nil {
			t.Errorf("%s: no error", name)
		}
	}
	if _, err := os.Stat(out); !errors.Is(err, fs.ErrNotExist) {
		t.Errorf("an object was written for a refused call: %v", err)
	}
	if _, _, err := section([]resource{{rtIcon, 1, []byte{1}}, {rtIcon, 1, []byte{2}}}); err == nil {
		t.Error("two icons with one ID: no error")
	}
}
