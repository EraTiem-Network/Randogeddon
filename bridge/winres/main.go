// Winres turns an .ico file into a COFF object holding it as the icon of a Windows executable: a .syso file, which
// the Go linker takes into a build of the package it lies in when its name fits the build's system and architecture
// (rsrc_windows_amd64.syso, rsrc_windows_arm64.syso; other builds ignore it by that name). The image's stage bridge
// (kotlin.Dockerfile) runs it before the builds; it isn't committed (.gitignore). Standard library only: no tool is
// downloaded, no CGO, and Go's own linker reads the result (internal linking, as every bridge build is linked).
//
//	go run ./winres winres/randogeddon.ico amd64 rsrc_windows_amd64.syso
//
// The object has one section, .rsrc, laid out as Windows reads resources: a directory by type, then by ID, then by
// language (0x0409), down to the data entries. Each picture of the .ico is an RT_ICON resource (IDs from 1, in the
// .ico's order, its bytes as they are: a PNG or a DIB), and the group that names them all is the RT_GROUP_ICON
// resource with ID 1, which Windows shows as the executable's icon. A data entry holds its data's address as an RVA,
// which only the linker knows: each one gets a relocation of the machine's "address without base" kind against the
// section's symbol, with the data's offset in the section in place (the linker adds the section's address).
package main

import (
	"bytes"
	"cmp"
	"debug/pe"
	"encoding/binary"
	"errors"
	"fmt"
	"os"
	"slices"
)

// The resource types, and the language the resources are given (English, United States).
const (
	rtIcon      = 3
	rtGroupIcon = 14
	language    = 0x0409
	groupID     = 1
)

// What the object's header, section and symbol say (named in the PE/COFF specification; debug/pe doesn't name all).
const (
	sectionFlags   = 0x40000040 // IMAGE_SCN_CNT_INITIALIZED_DATA | IMAGE_SCN_MEM_READ: read-only data
	symClassStatic = 3          // IMAGE_SYM_CLASS_STATIC: the section's own symbol
	fileHeaderSize = 20
	sectionSize    = 40
	relocSize      = 10
	dirSize        = 16 // a directory's table, before its entries
	dirEntrySize   = 8
	dataEntrySize  = 16
)

// target is what an architecture's object needs: its machine and its relocation of an address without base.
type target struct {
	machine uint16
	reloc   uint16
}

// targets are the architectures the bridge is built for on Windows.
var targets = map[string]target{
	"amd64": {pe.IMAGE_FILE_MACHINE_AMD64, 3}, // IMAGE_REL_AMD64_ADDR32NB
	"arm64": {pe.IMAGE_FILE_MACHINE_ARM64, 2}, // IMAGE_REL_ARM64_ADDR32NB
}

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, "winres:", err)
		os.Exit(1)
	}
}

// run reads the .ico (args[0]) and writes the object for the architecture (args[1]) to args[2].
func run(args []string) error {
	if len(args) != 3 {
		return errors.New("usage: winres <icon.ico> <amd64|arm64> <out.syso>")
	}
	t, ok := targets[args[1]]
	if !ok {
		return fmt.Errorf("no Windows architecture %q (amd64 or arm64)", args[1])
	}
	ico, err := os.ReadFile(args[0])
	if err != nil {
		return err
	}
	pictures, err := parseICO(ico)
	if err != nil {
		return fmt.Errorf("%s: %w", args[0], err)
	}
	obj, err := object(t, iconResources(pictures))
	if err != nil {
		return err
	}
	return os.WriteFile(args[2], obj, 0o644)
}

// picture is one picture of an .ico: its directory entry's fields and its bytes.
type picture struct {
	width, height, colors, reserved byte // 0 for 256 px wide or high; colors 0 for 8 bits and more
	planes, bits                    uint16
	data                            []byte
}

// parseICO reads an .ico file's pictures (ICONDIR, then one ICONDIRENTRY of 16 bytes each).
func parseICO(b []byte) ([]picture, error) {
	le := binary.LittleEndian
	if len(b) < 6 || le.Uint16(b[0:]) != 0 || le.Uint16(b[2:]) != 1 {
		return nil, errors.New("not an .ico file")
	}
	n := int(le.Uint16(b[4:]))
	if n == 0 {
		return nil, errors.New("an .ico file without a picture")
	}
	if len(b) < 6+16*n {
		return nil, errors.New("the .ico file ends inside its directory")
	}
	pictures := make([]picture, 0, n)
	for i := range n {
		e := b[6+16*i:]
		size, at := uint64(le.Uint32(e[8:])), uint64(le.Uint32(e[12:]))
		if size == 0 || at+size > uint64(len(b)) {
			return nil, fmt.Errorf("picture %d lies outside the .ico file", i+1)
		}
		pictures = append(pictures, picture{
			width:    e[0],
			height:   e[1],
			colors:   e[2],
			reserved: e[3],
			planes:   le.Uint16(e[4:]),
			bits:     le.Uint16(e[6:]),
			data:     b[at : at+size],
		})
	}
	return pictures, nil
}

// resource is one resource of the section: its type, its ID and its bytes (all in one language).
type resource struct {
	typ, id uint16
	data    []byte
}

// iconResources are the pictures as RT_ICON resources (IDs 1 to n) and the group naming them (GRPICONDIR: the
// .ico's directory with each entry's file offset replaced by the picture's resource ID).
func iconResources(pictures []picture) []resource {
	le := binary.LittleEndian
	group := make([]byte, 6, 6+14*len(pictures))
	le.PutUint16(group[2:], 1) // an icon, not a cursor
	le.PutUint16(group[4:], uint16(len(pictures)))
	res := make([]resource, 0, len(pictures)+1)
	for i, p := range pictures {
		id := uint16(i + 1)
		group = append(group, p.width, p.height, p.colors, p.reserved)
		group = le.AppendUint16(group, p.planes)
		group = le.AppendUint16(group, p.bits)
		group = le.AppendUint32(group, uint32(len(p.data)))
		group = le.AppendUint16(group, id)
		res = append(res, resource{rtIcon, id, p.data})
	}
	return append(res, resource{rtGroupIcon, groupID, group})
}

// section lays out the .rsrc section: the directories (types, then IDs, then the language), the data entries, then
// the data, each piece at a multiple of 8. It answers the section's bytes and the offsets of the data entries' first
// field (the data's RVA), which need a relocation each.
func section(res []resource) ([]byte, []uint32, error) {
	res = slices.Clone(res)
	// Windows looks resources up by a binary search: each directory's entries ascend by ID
	slices.SortStableFunc(res, func(a, b resource) int {
		return cmp.Or(cmp.Compare(a.typ, b.typ), cmp.Compare(a.id, b.id))
	})
	var types []uint16
	byType := map[uint16][]int{}
	for i, r := range res {
		if n := len(byType[r.typ]); n > 0 && res[byType[r.typ][n-1]].id == r.id {
			return nil, nil, fmt.Errorf("two resources of type %d with ID %d", r.typ, r.id)
		}
		if _, ok := byType[r.typ]; !ok {
			types = append(types, r.typ)
		}
		byType[r.typ] = append(byType[r.typ], i)
	}
	dir := func(entries int) int { return dirSize + dirEntrySize*entries }
	at := dir(len(types))
	typeDirs := make([]int, len(types))
	for i, t := range types {
		typeDirs[i], at = at, at+dir(len(byType[t]))
	}
	langDirs, entries, data := make([]int, len(res)), make([]int, len(res)), make([]int, len(res))
	for i := range res {
		langDirs[i], at = at, at+dir(1)
	}
	for i := range res {
		entries[i], at = at, at+dataEntrySize
	}
	for i, r := range res {
		data[i], at = at, align8(at+len(r.data))
	}
	if int64(at) > 1<<31 {
		return nil, nil, errors.New("the resources are too large for one section")
	}

	le := binary.LittleEndian
	out := make([]byte, at)
	// putDir writes a directory of ID entries at out[pos:], each pointing at a subdirectory or at a data entry
	putDir := func(pos int, ids []uint16, to []int, subdirectories bool) {
		le.PutUint16(out[pos+14:], uint16(len(ids))) // NumberOfIdEntries (no named entries)
		for i, id := range ids {
			e := pos + dirSize + dirEntrySize*i
			le.PutUint32(out[e:], uint32(id))
			offset := uint32(to[i])
			if subdirectories {
				offset |= 1 << 31
			}
			le.PutUint32(out[e+4:], offset)
		}
	}
	putDir(0, types, typeDirs, true)
	for i, t := range types {
		var ids []uint16
		var dirs []int
		for _, r := range byType[t] {
			ids, dirs = append(ids, res[r].id), append(dirs, langDirs[r])
		}
		putDir(typeDirs[i], ids, dirs, true)
	}
	relocs := make([]uint32, 0, len(res))
	for i, r := range res {
		putDir(langDirs[i], []uint16{language}, []int{entries[i]}, false)
		// The data's offset in the section, to which the linker adds the section's RVA; then its size (code page 0)
		le.PutUint32(out[entries[i]:], uint32(data[i]))
		le.PutUint32(out[entries[i]+4:], uint32(len(r.data)))
		copy(out[data[i]:], r.data)
		relocs = append(relocs, uint32(entries[i]))
	}
	return out, relocs, nil
}

func align8(n int) int { return (n + 7) &^ 7 }

// object is the COFF object for [t] holding the resources: the file header, the section's header, its bytes, its
// relocations, the symbol table (the section's symbol, which the relocations name) and an empty string table.
func object(t target, res []resource) ([]byte, error) {
	sect, relocs, err := section(res)
	if err != nil {
		return nil, err
	}
	if len(relocs) > 0xffff {
		return nil, errors.New("too many resources for one section's relocations")
	}
	name := [8]uint8{'.', 'r', 's', 'r', 'c'}
	sectAt := fileHeaderSize + sectionSize
	relocAt := sectAt + len(sect)
	symAt := relocAt + relocSize*len(relocs)
	peRelocs := make([]pe.Reloc, len(relocs))
	for i, r := range relocs {
		peRelocs[i] = pe.Reloc{VirtualAddress: r, SymbolTableIndex: 0, Type: t.reloc}
	}
	var b bytes.Buffer
	for _, v := range []any{
		pe.FileHeader{
			Machine:              t.machine,
			NumberOfSections:     1,
			PointerToSymbolTable: uint32(symAt),
			NumberOfSymbols:      1,
		},
		pe.SectionHeader32{
			Name:                 name,
			SizeOfRawData:        uint32(len(sect)),
			PointerToRawData:     uint32(sectAt),
			PointerToRelocations: uint32(relocAt),
			NumberOfRelocations:  uint16(len(relocs)),
			Characteristics:      sectionFlags,
		},
		sect,
		peRelocs,
		pe.COFFSymbol{Name: name, SectionNumber: 1, StorageClass: symClassStatic},
		uint32(4), // the string table's size, its own four bytes: no long names
	} {
		if err := binary.Write(&b, binary.LittleEndian, v); err != nil {
			return nil, err
		}
	}
	return b.Bytes(), nil
}
