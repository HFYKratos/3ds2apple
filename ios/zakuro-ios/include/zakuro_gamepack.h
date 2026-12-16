/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Copyright 2026 Kratos huang and the 3ds2apple contributors.
 *
 * zakuro_gamepack.h - per-game AOT GamePack C ABI, version 1.
 *
 * Part of 3ds2apple. The AOT-first desktop pipeline builds one
 * dylib per game ("GamePack-<TITLE_ID>.dylib") that carries the game's
 * 3dsrecomp-generated AOT code. The shipping shell dlopen()s it from the app
 * bundle and calls the pack's registration hook; the pack hands the generated
 * tables to the Zakuro runtime through the host API below.
 *
 * Pack side (exported by the pack; found with dlsym by ios/app/Sources/AOTPackageLoader.swift)
 * ---------------------------------------------------------------------------------------------
 *   uint64_t zk_gamepack_title_id(void);
 *       The 16-hex-digit 3DS title ID the pack was built for. The shell compares
 *       it with the catalog entry and refuses a pack built for another game.
 *
 *   uint32_t zk_gamepack_abi_version(void);
 *       The GamePack ABI version the pack implements; must equal
 *       ZK_GAMEPACK_ABI_VERSION (the shell's host ABI is 1).
 *
 *   int32_t zk_gamepack_register(uint32_t host_abi_version);
 *       Registration hook. REQUIRED: the shell refuses a pack that does not
 *       export it (a pack that cannot hand its AOT code to the runtime would
 *       only make zk_create fall back to the interpreter). Called on the main
 *       thread after dlopen, and again whenever the runtime's single
 *       registration slot names another title. A pack may carry a single code
 *       unit: when 3dsrecomp wrote recomp_module_count == 0 (the program has no
 *       CRO modules) the module table is empty and the entries table holds all
 *       of the code; the runtime accepts that shape. Results:
 *         0 = accepted, the pack's tables are now the runtime's AOT code;
 *         1 = host ABI mismatch (the pack does not speak this host's ABI);
 *         2 = the runtime refused the tables (empty/invalid tables, or a recomp
 *             interface version this runtime does not accept);
 *       any non-zero result makes the shell unregister/unload the pack and
 *       report the game as unavailable. The shim shipped in
 *       ios/zakuro-ios/gamepack/ returns 1 and 2 respectively; its 2 covers
 *       both host refusals (-1 invalid tables, -2 interface version).
 *
 * Host side (exported by libzakuro_ios.a / libzakuro_ios_sim.a, implemented in
 * ios/zakuro-ios/src/gamepack.rs)
 * ---------------------------------------------------------------------------------------------
 *   int32_t zk_register_gamepack(uint64_t title_id, uint32_t recomp_abi,
 *                                uint32_t generation,
 *                                const void *entries, uint32_t entry_count,
 *                                const void *modules, uint32_t module_count,
 *                                const void *origins);
 *       Registers the pack's generated tables so the next zk_create() runs them
 *       as AOT code. module_count may be 0, the normal shape of a port whose
 *       program is a single code unit (3dsrecomp writes
 *       recomp_module_count = units.len() - 1): the empty module table is never
 *       read and modules may be NULL then. The entries and origins pointers and
 *       a non-zero entry_count are always required. Returns 0 on success, -1 for
 *       invalid arguments or unusable tables, -2 when the tables' recomp
 *       interface version is not one this runtime accepts. The pointers must
 *       stay valid for the whole process: they are constants inside the loaded
 *       pack, which the shell never unloads.
 *
 *   int32_t zk_unregister_gamepack(void);       forget the registered pack (0)
 *   int32_t zk_gamepack_registered(void);      1 when a pack is registered
 *   uint64_t zk_registered_gamepack_title_id(void);  the registered pack's title (0 = none)
 *
 * The table layout and interface version are declared by the 3dsrecomp
 * generated recomp.h ("Exported symbols"): recomp_abi, recomp_generation,
 * recomp_entry_count, recomp_entries, recomp_module_count, recomp_modules and
 * recomp_origins. A program with no CRO modules (a single code unit) has
 * recomp_module_count == 0 and an empty recomp_modules table; that is a
 * complete program, not a broken pack. A pack links one game's generated
 * archive and no copy of the runtime; the host symbols are resolved from the
 * app at dlopen time.
 */
#ifndef ZAKURO_GAMEPACK_H
#define ZAKURO_GAMEPACK_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* The GamePack contract version this header describes: the pack's exports, the
 * registration signature and the host API. Bump together with
 * AOTPackageLoader.hostABIVersion and the desktop pack pipeline. */
#define ZK_GAMEPACK_ABI_VERSION 1u

/* --- pack side ---------------------------------------------------------- */

uint64_t zk_gamepack_title_id(void);
uint32_t zk_gamepack_abi_version(void);
int32_t zk_gamepack_register(uint32_t host_abi_version);

/* --- host side ---------------------------------------------------------- */

int32_t zk_register_gamepack(uint64_t title_id,
                             uint32_t recomp_abi,
                             uint32_t generation,
                             const void *entries,
                             uint32_t entry_count,
                             const void *modules,
                             uint32_t module_count,
                             const void *origins);
int32_t zk_unregister_gamepack(void);
int32_t zk_gamepack_registered(void);
uint64_t zk_registered_gamepack_title_id(void);

#ifdef __cplusplus
}
#endif

#endif /* ZAKURO_GAMEPACK_H */
