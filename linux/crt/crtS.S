/* SPDX-License-Identifier: MPL-2.0 */
/* Linked first into a shared library for the Linux unit: its handle, and its
   atexit and static destructors run when it is unloaded. */
    .syntax unified
    @ The linker keeps the attributes of the first object, this one; the unit's
    @ loader refuses, without a word, a library that does not say hard-float.
    .eabi_attribute 28, 1       @ Tag_ABI_VFP_args: VFP registers
    .arm
    .text
    .type nbt_unload, %function
nbt_unload:
    ldr r0, 1f
0:  add r0, pc, r0
    b __cxa_finalize
1:  .word __dso_handle - (0b + 8)
    .size nbt_unload, . - nbt_unload

    .section .fini_array,"aw",%fini_array
    .balign 4
    .word nbt_unload

    .data
    .globl __dso_handle
    .hidden __dso_handle
    .type __dso_handle, %object
    .balign 4
__dso_handle:
    .word __dso_handle
    .size __dso_handle, 4
    .section .note.GNU-stack,"",%progbits
