/* The compiled menu, built into the loader. SPDX-License-Identifier: GPL-3.0-or-later */
    .section .rodata.menu, "a"
    .p2align 4
    .globl menu_script, menu_script_end
menu_script:
    .incbin "noctra.gscc"
menu_script_end:
