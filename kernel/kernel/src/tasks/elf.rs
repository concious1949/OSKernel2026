use alloc::vec::Vec;
use log::warn;
use syscalls::Errno;
use xmas_elf::{
    header::Type as ElfType,
    program::Type,
    sections::SectionData,
    symbol_table::{DynEntry64, Entry},
    ElfFile,
};

/// A pending RELATIVE relocation to apply after the ELF buffer is no longer borrowed.
pub struct PendingReloc {
    pub r_offset: u64,
    pub r_addend: u64,
}

pub trait ElfExtra {
    fn get_ph_addr(&self) -> Result<u64, Errno>;
    fn dynsym(&self) -> Result<&[DynEntry64], &'static str>;
    fn relocate(&self, base: usize) -> Result<usize, &str>;
}

impl ElfExtra for ElfFile<'_> {
    fn get_ph_addr(&self) -> Result<u64, Errno> {
        if let Some(phdr) = self
            .program_iter()
            .find(|ph| ph.get_type() == Ok(Type::Phdr))
        {
            Ok(phdr.virtual_addr())
        } else if let Some(elf_addr) = self
            .program_iter()
            .find(|ph| ph.get_type() == Ok(Type::Load) && ph.offset() == 0)
        {
            Ok(elf_addr.virtual_addr() + self.header.pt2.ph_offset())
        } else {
            warn!("elf: no phdr found, tls might not work");
            Err(Errno::EBADF)
        }
    }

    fn dynsym(&self) -> Result<&[DynEntry64], &'static str> {
        match self
            .find_section_by_name(".dynsym")
            .ok_or(".dynsym not found")?
            .get_data(self)
            .map_err(|_| "corrupted .dynsym")?
        {
            SectionData::DynSymbolTable64(dsym) => Ok(dsym),
            _ => Err("bad .dynsym"),
        }
    }

    fn relocate(&self, base: usize) -> Result<usize, &str> {
        // Determine load bias from the ELF type, not from the presence of
        // .rela.dyn.  ET_EXEC binaries (e.g. the official contest busybox)
        // can carry a .rela.dyn full of R_*_NONE entries and must still be
        // loaded at their fixed link-time addresses (base=0).
        match self.header.pt2.type_().as_type() {
            ElfType::Executable => {
                // ET_EXEC: fixed link-time addresses, no base adjustment.
                Ok(0)
            }
            ElfType::SharedObject => {
                // ET_DYN: PIE or shared library.  Apply base only when
                // .rela.dyn exists so the caller can patch addresses.
                if self.find_section_by_name(".rela.dyn").is_some() {
                    Ok(base)
                } else {
                    Ok(0)
                }
            }
            _ => Err("unsupported ELF type"),
        }
    }
}

/// Parse .rela.dyn directly from raw ELF bytes, bypassing xmas_elf section headers.
/// Returns RELATIVE relocations (type 3/8) that need to be applied at load time.
pub fn collect_relative_relocations(raw: &[u8]) -> Vec<PendingReloc> {
    let mut result = Vec::new();

    if raw.len() < 64 {
        return result;
    }
    let is_64 = raw[4] == 2; // ELFCLASS64
    if !is_64 {
        return result;
    }

    let sh_offset = u64::from_le_bytes(raw[40..48].try_into().unwrap()) as usize;
    let sh_entry_size = u16::from_le_bytes(raw[58..60].try_into().unwrap()) as usize;
    let sh_count = u16::from_le_bytes(raw[60..62].try_into().unwrap()) as usize;
    let sh_str_index = u16::from_le_bytes(raw[62..64].try_into().unwrap()) as usize;

    if sh_offset == 0 || sh_count == 0 || sh_entry_size == 0 {
        return result;
    }

    // Read the section header string table
    let shstrtab_hdr_off = sh_offset + sh_str_index * sh_entry_size;
    if shstrtab_hdr_off + sh_entry_size > raw.len() {
        return result;
    }
    let shstrtab_offset = u64::from_le_bytes(raw[shstrtab_hdr_off + 24..shstrtab_hdr_off + 32].try_into().unwrap()) as usize;
    let shstrtab_size = u64::from_le_bytes(raw[shstrtab_hdr_off + 32..shstrtab_hdr_off + 40].try_into().unwrap()) as usize;

    if shstrtab_offset + shstrtab_size > raw.len() {
        return result;
    }
    let shstrtab = &raw[shstrtab_offset..shstrtab_offset + shstrtab_size];

    // Find .rela.dyn and .dynsym sections
    let mut rela_dyn_offset: Option<usize> = None;
    let mut rela_dyn_size: Option<usize> = None;
    let mut rela_dyn_entsize: Option<usize> = None;
    let mut dynsym_offset: Option<usize> = None;
    let mut dynsym_size: Option<usize> = None;
    let mut dynsym_entsize: Option<usize> = None;

    for i in 0..sh_count {
        let hdr_off = sh_offset + i * sh_entry_size;
        if hdr_off + sh_entry_size > raw.len() {
            break;
        }
        let name_offset = u32::from_le_bytes(raw[hdr_off..hdr_off + 4].try_into().unwrap()) as usize;
        if name_offset >= shstrtab.len() {
            continue;
        }
        let name_end = shstrtab[name_offset..].iter().position(|&b| b == 0).unwrap_or(0);
        let name = &shstrtab[name_offset..name_offset + name_end];

        if name == b".rela.dyn" {
            let sec_offset = u64::from_le_bytes(raw[hdr_off + 24..hdr_off + 32].try_into().unwrap()) as usize;
            let sec_size = u64::from_le_bytes(raw[hdr_off + 32..hdr_off + 40].try_into().unwrap()) as usize;
            let sec_entsize = u64::from_le_bytes(raw[hdr_off + 56..hdr_off + 64].try_into().unwrap()) as usize;
            rela_dyn_offset = Some(sec_offset);
            rela_dyn_size = Some(sec_size);
            rela_dyn_entsize = Some(if sec_entsize > 0 { sec_entsize } else { 24 });
        }
        if name == b".dynsym" {
            let sec_offset = u64::from_le_bytes(raw[hdr_off + 24..hdr_off + 32].try_into().unwrap()) as usize;
            let sec_size = u64::from_le_bytes(raw[hdr_off + 32..hdr_off + 40].try_into().unwrap()) as usize;
            let sec_entsize = u64::from_le_bytes(raw[hdr_off + 56..hdr_off + 64].try_into().unwrap()) as usize;
            dynsym_offset = Some(sec_offset);
            dynsym_size = Some(sec_size);
            dynsym_entsize = Some(if sec_entsize > 0 { sec_entsize } else { 24 }); // Elf64_Sym = 24 bytes
        }
    }

    let (Some(sec_off), Some(sec_size), Some(entsize)) = (rela_dyn_offset, rela_dyn_size, rela_dyn_entsize) else {
        return result;
    };

    if sec_off + sec_size > raw.len() {
        return result;
    }

    // Parse .dynsym for symbol-based relocations (type 2)
    let dynsym_entries: Vec<(u64,)> = if let (Some(doff), Some(dsize), Some(dentsize)) = (dynsym_offset, dynsym_size, dynsym_entsize) {
        if doff + dsize <= raw.len() && dentsize >= 24 {
            let count = dsize / dentsize;
            let mut syms = Vec::with_capacity(count);
            for j in 0..count {
                let sym_off = doff + j * dentsize;
                if sym_off + 24 > raw.len() { break; }
                // Elf64_Sym: name(4), info(1), other(1), shndx(2), value(8), size(8)
                let st_value = u64::from_le_bytes(raw[sym_off + 8..sym_off + 16].try_into().unwrap());
                syms.push((st_value,));
            }
            syms
        } else {
            Vec::new()
        }
    } else {
        Vec::new()
    };

    let num_entries = sec_size / entsize;
    for i in 0..num_entries {
        let entry_off = sec_off + i * entsize;
        if entry_off + 24 > raw.len() {
            break;
        }
        let r_offset = u64::from_le_bytes(raw[entry_off..entry_off + 8].try_into().unwrap());
        let r_info = u64::from_le_bytes(raw[entry_off + 8..entry_off + 16].try_into().unwrap());
        let r_addend = i64::from_le_bytes(raw[entry_off + 16..entry_off + 24].try_into().unwrap());

        let r_type = (r_info & 0xffffffff) as u32;
        let r_sym = (r_info >> 32) as u32;

        const REL_RELATIVE: u32 = 8;
        const R_RISCV_64: u32 = 2;
        const R_RISCV_RELATIVE: u32 = 3;
        const R_AARCH64_RELATIVE: u32 = 0x403;
        const R_AARCH64_ABS64: u32 = 0x101;

        match r_type {
            REL_RELATIVE | R_RISCV_RELATIVE | R_AARCH64_RELATIVE => {
                result.push(PendingReloc {
                    r_offset,
                    r_addend: r_addend as u64,
                });
            }
            R_RISCV_64 | R_AARCH64_ABS64 => {
                // Symbol-based absolute relocation: *(offset) = S + A
                // We need the symbol value from .dynsym.
                // For PIEs, S is relative to 0, so final value = base + S + A.
                // Since we don't know base here, store S + A and let the
                // caller add base during application.
                let sym_idx = r_sym as usize;
                let sym_value = if sym_idx < dynsym_entries.len() {
                    dynsym_entries[sym_idx].0
                } else {
                    0
                };
                result.push(PendingReloc {
                    r_offset,
                    r_addend: sym_value.wrapping_add(r_addend as u64),
                });
            }
            _ => {
                // Unknown type — skip
            }
        }
    }

    result
}

/// Apply RELATIVE relocations to the buffer.
pub fn apply_relative_relocations(
    base: usize,
    buffer: &mut [u8],
    relocs: &[PendingReloc],
    load_segments: &[(u64, u64, u64)],
) {
    let mut applied = 0usize;
    for reloc in relocs {
        let r_offset = reloc.r_offset;
        let mut buf_offset: Option<usize> = None;
        for &(seg_vaddr, seg_foff, seg_fsize) in load_segments {
            if r_offset >= seg_vaddr && r_offset < seg_vaddr + seg_fsize {
                buf_offset = Some((r_offset - seg_vaddr + seg_foff) as usize);
                break;
            }
        }
        let Some(boff) = buf_offset else {
            continue;
        };
        if boff + 8 > buffer.len() {
            continue;
        }
        let new_val = (base as u64).wrapping_add(reloc.r_addend);
        buffer[boff..boff + 8].copy_from_slice(&new_val.to_le_bytes());
        applied += 1;
    }
    if applied > 0 {
        println!("[relocate] applied {} RELATIVE relocations at base={:#x}", applied, base);
    }
}
