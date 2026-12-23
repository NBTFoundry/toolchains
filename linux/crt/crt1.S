/* SPDX-License-Identifier: MPL-2.0 */
/* Entry point of a program for the Linux unit (glibc 2.15, ARMv7 hard-float),
   position-independent or not. The loader enters with the exit handler it
   wants run in r0, and argc, argv and the environment on the stack. */
    .syntax unified
    @ The linker keeps the attributes of the first object, this one; the unit's
    @ loader refuses, without a word, a library that does not say hard-float.
    .eabi_attribute 28, 1       @ Tag_ABI_VFP_args: VFP registers
    .arm
    .text
    .globl _start
    .type _start, %function
    .fnstart
_start:
    .cantunwind
    mov fp, #0
    mov lr, #0
    pop {r1}                @ argc
    mov r2, sp              @ argv
    push {r2}               @ __libc_start_main(main, argc, argv, init, fini,
    push {r0}               @                   rtld_fini, stack_end)
    ldr r12, 1f
0:  add r12, pc, r12        @ fini
    push {r12}
    ldr r3, 2f
3:  add r3, pc, r3          @ init
    ldr r0, 4f
5:  add r0, pc, r0          @ main
    bl __libc_start_main
    udf #0
1:  .word nbt_fini - (0b + 8)
2:  .word nbt_init - (3b + 8)
4:  .word nbt_main - (5b + 8)
    .fnend
    .size _start, . - _start

@ main may be in any object of the program: a branch reaches it at any address.
    .type nbt_main, %function
nbt_main:
    b main

@ init(argc, argv, envp): the program's constructors, in order.
    .type nbt_init, %function
nbt_init:
    push {r4, r5, r6, r7, r8, lr}
    mov r6, r0
    mov r7, r1
    mov r8, r2
    ldr r4, 1f
0:  add r4, pc, r4
    ldr r5, 2f
3:  add r5, pc, r5
4:  cmp r4, r5
    popeq {r4, r5, r6, r7, r8, pc}
    mov r0, r6
    mov r1, r7
    mov r2, r8
    ldr r3, [r4], #4
    blx r3
    b 4b
1:  .word __init_array_start - (0b + 8)
2:  .word __init_array_end - (3b + 8)

@ The loader runs the program's destructors (DT_FINI_ARRAY).
    .type nbt_fini, %function
nbt_fini:
    bx lr

    .hidden __init_array_start
    .hidden __init_array_end

    .data
    .globl __dso_handle
    .hidden __dso_handle
    .type __dso_handle, %object
    .balign 4
__dso_handle:
    .word 0
    .size __dso_handle, 4

@ The loader, here rather than as an argument of the linker: MSYS2 rewrites
@ /lib/... there into a Windows path. "R" keeps it from --gc-sections.
    .section .interp, "aR", %progbits
    .asciz "/lib/ld-linux-armhf.so.3"

    .section .note.GNU-stack,"",%progbits
