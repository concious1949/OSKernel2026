macro_rules! includes_trap_macros {
    () => {
        r#"
        .ifndef REGS_TRAP_MACROS_FLAG
        .equ REGS_TRAP_MACROS_FLAG, 1

        // 2, 4, 1
        .macro FIXUP_EX from, to, fix
        .if \fix
            .section .fixup, "ax"
        \to:
            li.w	$a0, -1
            jr	$ra
            .previous
        .endif
            .section __ex_table, "a"
            .word	\from\()b, \to\()b
            .previous
        .endm

        .equ KSAVE_KSP,  0x30
        .equ KSAVE_CTX,  0x31
        .equ KSAVE_USP,  0x32
        .equ LA_CSR_PGDL,          0x19    /* Page table base address when VA[47] = 0 */
        .equ LA_CSR_PGDH,          0x1a    /* Page table base address when VA[47] = 1 */
        .equ LA_CSR_PGD,           0x1b    /* Page table base */
        .equ LA_CSR_TLBRENTRY,     0x88    /* TLB refill exception entry */
        .equ LA_CSR_TLBRBADV,      0x89    /* TLB refill badvaddr */
        .equ LA_CSR_TLBRERA,       0x8a    /* TLB refill ERA */
        .equ LA_CSR_TLBRSAVE,      0x8b    /* KScratch for TLB refill exception */
        .equ LA_CSR_TLBRELO0,      0x8c    /* TLB refill entrylo0 */
        .equ LA_CSR_TLBRELO1,      0x8d    /* TLB refill entrylo1 */
        .equ LA_CSR_TLBREHI,       0x8e    /* TLB refill entryhi */
        .macro SAVE_REGS
            // Save $t0 early and enable SXE so that the following
            // vst instructions never re-trigger SXD.
            st.d    $t0, $sp, 12*8
            csrrd   $t0, 0x2
            ori     $t0, $t0, 0x2
            csrwr   $t0, 0x2

            st.d    $ra, $sp,  1*8
            st.d    $tp, $sp,  2*8
            st.d    $a0, $sp,  4*8
            st.d    $a1, $sp,  5*8
            st.d    $a2, $sp,  6*8
            st.d    $a3, $sp,  7*8
            st.d    $a4, $sp,  8*8
            st.d    $a5, $sp,  9*8
            st.d    $a6, $sp, 10*8
            st.d    $a7, $sp, 11*8
            // $t0 already saved above
            st.d    $t1, $sp, 13*8
            st.d    $t2, $sp, 14*8
            st.d    $t3, $sp, 15*8
            st.d    $t4, $sp, 16*8
            st.d    $t5, $sp, 17*8
            st.d    $t6, $sp, 18*8
            st.d    $t7, $sp, 19*8
            st.d    $t8, $sp, 20*8
            st.d    $r21,$sp, 21*8
            st.d    $fp, $sp, 22*8
            st.d    $s0, $sp, 23*8
            st.d    $s1, $sp, 24*8
            st.d    $s2, $sp, 25*8
            st.d    $s3, $sp, 26*8
            st.d    $s4, $sp, 27*8
            st.d    $s5, $sp, 28*8
            st.d    $s6, $sp, 29*8
            st.d    $s7, $sp, 30*8
            st.d    $s8, $sp, 31*8
            csrrd   $t0, KSAVE_USP
            st.d    $t0, $sp,  3*8

            csrrd	$t0, 0x1
            st.d	$t0, $sp, 8*32  // prmd

            csrrd   $t0, 0x6
            st.d    $t0, $sp, 8*33  // era

            // Full 128-bit LSX vector registers.
            // Offsets are 16-byte slots (2 × usize) after era:
            //   vr[0]  at 34*8,  vr[1]  at 34*8+16, …
            //   vr[31] at 34*8+31*16 = 96*8
            vst     $vr0,  $sp, 34*8
            vst     $vr1,  $sp, 34*8+16
            vst     $vr2,  $sp, 34*8+32
            vst     $vr3,  $sp, 34*8+48
            vst     $vr4,  $sp, 34*8+64
            vst     $vr5,  $sp, 34*8+80
            vst     $vr6,  $sp, 34*8+96
            vst     $vr7,  $sp, 34*8+112
            vst     $vr8,  $sp, 34*8+128
            vst     $vr9,  $sp, 34*8+144
            vst     $vr10, $sp, 34*8+160
            vst     $vr11, $sp, 34*8+176
            vst     $vr12, $sp, 34*8+192
            vst     $vr13, $sp, 34*8+208
            vst     $vr14, $sp, 34*8+224
            vst     $vr15, $sp, 34*8+240
            vst     $vr16, $sp, 34*8+256
            vst     $vr17, $sp, 34*8+272
            vst     $vr18, $sp, 34*8+288
            vst     $vr19, $sp, 34*8+304
            vst     $vr20, $sp, 34*8+320
            vst     $vr21, $sp, 34*8+336
            vst     $vr22, $sp, 34*8+352
            vst     $vr23, $sp, 34*8+368
            vst     $vr24, $sp, 34*8+384
            vst     $vr25, $sp, 34*8+400
            vst     $vr26, $sp, 34*8+416
            vst     $vr27, $sp, 34*8+432
            vst     $vr28, $sp, 34*8+448
            vst     $vr29, $sp, 34*8+464
            vst     $vr30, $sp, 34*8+480
            vst     $vr31, $sp, 34*8+496

            // fcc[0..7] packed at 98*8 (after 32×16-byte VRs)
            movcf2gr  $t0, $fcc0
            move      $t1, $t0
            movcf2gr  $t0, $fcc1
            bstrins.d $t1, $t0, 15, 8
            movcf2gr  $t0, $fcc2
            bstrins.d $t1, $t0, 23, 16
            movcf2gr  $t0, $fcc3
            bstrins.d $t1, $t0, 31, 24
            movcf2gr  $t0, $fcc4
            bstrins.d $t1, $t0, 39, 32
            movcf2gr  $t0, $fcc5
            bstrins.d $t1, $t0, 47, 40
            movcf2gr  $t0, $fcc6
            bstrins.d $t1, $t0, 55, 48
            movcf2gr  $t0, $fcc7
            bstrins.d $t1, $t0, 63, 56
            st.d      $t1, $sp, 98*8

            movfcsr2gr $t0, $fcsr0
            st.w       $t0, $sp, 99*8
        .endm

        .macro LOAD_REGS
            // Enable SXE before vld so we never re-trigger SXD during
            // context restore.
            csrrd   $t0, 0x2
            ori     $t0, $t0, 0x2
            csrwr   $t0, 0x2

            ld.d    $t0, $sp, 32*8
            ori     $t0, $t0, 0x4    // keep user-mode timer interrupts enabled
            csrwr   $t0, 0x1        // Write PRMD(PLV PIE PWE) to prmd

            ld.d    $t0, $sp, 33*8
            csrwr   $t0, 0x6        // Write Exception Address to ERA

            // Full 128-bit LSX vector registers (offsets match SAVE_REGS)
            vld     $vr0,  $sp, 34*8
            vld     $vr1,  $sp, 34*8+16
            vld     $vr2,  $sp, 34*8+32
            vld     $vr3,  $sp, 34*8+48
            vld     $vr4,  $sp, 34*8+64
            vld     $vr5,  $sp, 34*8+80
            vld     $vr6,  $sp, 34*8+96
            vld     $vr7,  $sp, 34*8+112
            vld     $vr8,  $sp, 34*8+128
            vld     $vr9,  $sp, 34*8+144
            vld     $vr10, $sp, 34*8+160
            vld     $vr11, $sp, 34*8+176
            vld     $vr12, $sp, 34*8+192
            vld     $vr13, $sp, 34*8+208
            vld     $vr14, $sp, 34*8+224
            vld     $vr15, $sp, 34*8+240
            vld     $vr16, $sp, 34*8+256
            vld     $vr17, $sp, 34*8+272
            vld     $vr18, $sp, 34*8+288
            vld     $vr19, $sp, 34*8+304
            vld     $vr20, $sp, 34*8+320
            vld     $vr21, $sp, 34*8+336
            vld     $vr22, $sp, 34*8+352
            vld     $vr23, $sp, 34*8+368
            vld     $vr24, $sp, 34*8+384
            vld     $vr25, $sp, 34*8+400
            vld     $vr26, $sp, 34*8+416
            vld     $vr27, $sp, 34*8+432
            vld     $vr28, $sp, 34*8+448
            vld     $vr29, $sp, 34*8+464
            vld     $vr30, $sp, 34*8+480
            vld     $vr31, $sp, 34*8+496

            ld.d       $t0, $sp, 98*8
            bstrpick.d $t1, $t0, 7, 0
            movgr2cf   $fcc0, $t1
            bstrpick.d $t1, $t0, 15, 8
            movgr2cf   $fcc1, $t1
            bstrpick.d $t1, $t0, 23, 16
            movgr2cf   $fcc2, $t1
            bstrpick.d $t1, $t0, 31, 24
            movgr2cf   $fcc3, $t1
            bstrpick.d $t1, $t0, 39, 32
            movgr2cf   $fcc4, $t1
            bstrpick.d $t1, $t0, 47, 40
            movgr2cf   $fcc5, $t1
            bstrpick.d $t1, $t0, 55, 48
            movgr2cf   $fcc6, $t1
            bstrpick.d $t1, $t0, 63, 56
            movgr2cf   $fcc7, $t1

            ld.w       $t0, $sp, 99*8
            movgr2fcsr $fcsr0, $t0

            ld.d    $ra, $sp, 1*8
            ld.d    $tp, $sp, 2*8
            ld.d    $a0, $sp, 4*8
            ld.d    $a1, $sp, 5*8
            ld.d    $a2, $sp, 6*8
            ld.d    $a3, $sp, 7*8
            ld.d    $a4, $sp, 8*8
            ld.d    $a5, $sp, 9*8
            ld.d    $a6, $sp, 10*8
            ld.d    $a7, $sp, 11*8
            ld.d    $t0, $sp, 12*8
            ld.d    $t1, $sp, 13*8
            ld.d    $t2, $sp, 14*8
            ld.d    $t3, $sp, 15*8
            ld.d    $t4, $sp, 16*8
            ld.d    $t5, $sp, 17*8
            ld.d    $t6, $sp, 18*8
            ld.d    $t7, $sp, 19*8
            ld.d    $t8, $sp, 20*8
            ld.d    $r21,$sp, 21*8
            ld.d    $fp, $sp, 22*8
            ld.d    $s0, $sp, 23*8
            ld.d    $s1, $sp, 24*8
            ld.d    $s2, $sp, 25*8
            ld.d    $s3, $sp, 26*8
            ld.d    $s4, $sp, 27*8
            ld.d    $s5, $sp, 28*8
            ld.d    $s6, $sp, 29*8
            ld.d    $s7, $sp, 30*8
            ld.d    $s8, $sp, 31*8

            // restore sp
            ld.d    $sp, $sp, 3*8
        .endm

        .endif
        "#
    }
}
