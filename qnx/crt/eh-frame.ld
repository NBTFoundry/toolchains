/* SPDX-License-Identifier: MPL-2.0 */
/* NBT toolchain, QNX 6.5 target (x86): where the program's unwind tables are,
 * for libunwind (bare metal: exceptions never leave the program). Given to
 * the linker after crt1.o; it adds symbols, not a layout. */
PROVIDE_HIDDEN(__eh_frame_start = ADDR(.eh_frame));
PROVIDE_HIDDEN(__eh_frame_end = ADDR(.eh_frame) + SIZEOF(.eh_frame));
PROVIDE_HIDDEN(__eh_frame_hdr_start = ADDR(.eh_frame_hdr));
PROVIDE_HIDDEN(__eh_frame_hdr_end = ADDR(.eh_frame_hdr) + SIZEOF(.eh_frame_hdr));
