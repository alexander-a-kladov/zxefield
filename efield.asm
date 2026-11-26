; ===========================================================================
;  ELECTRIC FIELD LINES OF TWO POINT CHARGES  -  ZX Spectrum 48K, Z80 asm
;  Assembler: pasmo   (pasmo --tapbas efield.asm efield.tap)
;
;  KEYS
;     1 / 2   select charge 1 or charge 2 (selected one blinks)
;     Q / A   move selected charge up / down
;     O / P   move selected charge left / right
;     W / S   charge  +1 / -1   (range -25 .. +25, holding repeats)
;
;  HOW IT WORKS
;   - The number of field lines leaving a charge equals |q|.
;   - Each line is traced with small steps along the field direction
;     E = q1*r1/|r1|^3 + q2*r2/|r2|^3   (direction only is needed, so
;     1/r^3 comes from a small table + "floating point" style shifting).
;   - Positive charge: lines are traced along E, negative: against E.
;   - If the charges have opposite signs only the stronger one emits lines
;     (they are the same lines that end on the weaker one). Equal charges
;     of equal sign both emit lines.
;   - Any relevant key press aborts the drawing at once and redraws, so
;     dragging a charge around is responsive.
; ===========================================================================

        ORG 0x8000

; ---- tunable constants ----------------------------------------------------
MOVESTEP EQU 2          ; pixels moved per key scan
XMIN    EQU 6
XMAX    EQU 249
YMIN    EQU 6
YMAX    EQU 168
MAXSTEPS EQU 450        ; maximum steps for one field line
FIELDH  EQU 176         ; field area height (bottom 2 text rows are status)
FONT    EQU 0x3C00      ; ROM font: char c is at FONT + c*8

; ---------------------------------------------------------------------------
START:
        LD SP,0xFF00
        XOR A
        OUT (0xFE),A            ; black border
        CALL INITSQ
        EI
MAINLOOP:
        LD SP,0xFF00
        CALL REDRAW
IDLE:   HALT
        CALL KEYPROC
        JR NC,IDLE
        JR MAINLOOP

ABORTED:                        ; jumped to from deep inside the drawing
        LD SP,0xFF00
        CALL KEYPROC
        JR MAINLOOP

; ---------------------------------------------------------------------------
REDRAW:
        CALL CLS
        CALL DRAWCHARGES
        CALL DRAWTEXT
        CALL DRAWLINES
        RET

CLS:
        LD HL,0x4000
        LD DE,0x4001
        LD BC,0x17FF
        LD (HL),0
        LDIR
        LD HL,0x5800
        LD DE,0x5801
        LD BC,0x02FF
        LD (HL),0x47            ; bright white ink on black
        LDIR
        RET

; ---------------------------------------------------------------------------
;  KEYBOARD
;  KEYSCAN -> A = bit mask of relevant keys held, Z flag set if none
;    bit0 '1'  bit1 '2'  bit2 Q(up)  bit3 A(down)  bit4 O(left)
;    bit5 P(right)  bit6 W(q+)  bit7 S(q-)
; ---------------------------------------------------------------------------
KEYSCAN:
        LD A,0xF7
        IN A,(0xFE)
        CPL
        AND 3
        LD C,A                  ; keys 1,2 -> bits 0,1
        LD A,0xFB
        IN A,(0xFE)
        CPL
        LD B,A
        BIT 0,B                 ; Q
        JR Z,KS1
        SET 2,C
KS1:    BIT 1,B                 ; W
        JR Z,KS2
        SET 6,C
KS2:    LD A,0xFD
        IN A,(0xFE)
        CPL
        LD B,A
        BIT 0,B                 ; A
        JR Z,KS3
        SET 3,C
KS3:    BIT 1,B                 ; S
        JR Z,KS4
        SET 7,C
KS4:    LD A,0xDF
        IN A,(0xFE)
        CPL
        LD B,A
        BIT 1,B                 ; O
        JR Z,KS5
        SET 4,C
KS5:    BIT 0,B                 ; P
        JR Z,KS6
        SET 5,C
KS6:    LD A,C
        OR A
        RET

; KEYPROC: apply keys to the state. Carry set if a key was handled.
KEYPROC:
        CALL KEYSCAN
        RET Z                   ; (carry is clear here)
        LD C,A
        BIT 0,C
        JR Z,KP1
        XOR A
        LD (SEL),A
KP1:    BIT 1,C
        JR Z,KP2
        LD A,1
        LD (SEL),A
KP2:    LD A,(SEL)
        LD E,A
        ADD A,A
        ADD A,E                 ; SEL*3
        LD E,A
        LD D,0
        LD HL,CHARGES
        ADD HL,DE               ; HL -> x of selected charge
        LD D,0                  ; D = "delay needed" flag
        BIT 4,C                 ; O  left
        JR Z,KP3
        LD A,(HL)
        SUB MOVESTEP
        CP XMIN
        JR C,KP3
        LD (HL),A
KP3:    BIT 5,C                 ; P  right
        JR Z,KP4
        LD A,(HL)
        ADD A,MOVESTEP
        CP XMAX+1
        JR NC,KP4
        LD (HL),A
KP4:    INC HL                  ; -> y
        BIT 2,C                 ; Q  up
        JR Z,KP5
        LD A,(HL)
        SUB MOVESTEP
        CP YMIN
        JR C,KP5
        LD (HL),A
KP5:    BIT 3,C                 ; A  down
        JR Z,KP6
        LD A,(HL)
        ADD A,MOVESTEP
        CP YMAX+1
        JR NC,KP6
        LD (HL),A
KP6:    INC HL                  ; -> q
        BIT 6,C                 ; W  q+1
        JR Z,KP7
        LD D,1
        LD A,(HL)
        CP 25
        JR Z,KP7
        INC (HL)
KP7:    BIT 7,C                 ; S  q-1
        JR Z,KP8
        LD D,1
        LD A,(HL)
        CP 0xE7                 ; -25
        JR Z,KP8
        DEC (HL)
KP8:    LD A,D
        OR A
        JR Z,KP9
        LD B,6                  ; key repeat delay for charge changes
KPD:    HALT
        DJNZ KPD
KP9:    SCF
        RET

; ---------------------------------------------------------------------------
;  DRAWING THE CHARGES (7x7 sprites + coloured attribute cells)
; ---------------------------------------------------------------------------
DRAWCHARGES:
        LD HL,CHARGES
        XOR A
        LD (CHIDX),A
DC1:    LD A,(HL)
        LD (SPX),A
        INC HL
        LD A,(HL)
        LD (SPY),A
        INC HL
        LD A,(HL)               ; q
        INC HL
        LD (DCNEXT),HL
        OR A
        JR Z,DCZ
        JP M,DCN
        LD HL,SPRPOS
        LD C,0x42               ; red
        JR DC2
DCN:    LD HL,SPRNEG
        LD C,0x45               ; cyan
        JR DC2
DCZ:    LD HL,SPRZERO
        LD C,0x44               ; green
DC2:    LD A,(SEL)
        LD B,A
        LD A,(CHIDX)
        CP B
        JR NZ,DC3
        SET 7,C                 ; selected charge blinks
DC3:    LD A,C
        LD (SPCOL),A
        CALL DRAWSPR
        CALL SETATTR
        LD HL,(DCNEXT)
        LD A,(CHIDX)
        INC A
        LD (CHIDX),A
        CP 2
        JR NZ,DC1
        RET

; DRAWSPR: HL -> 7 bytes (bit7 = left column), centre in SPX,SPY
DRAWSPR:
        LD (SPPTR),HL
        LD A,(SPY)
        SUB 3
        LD (SPCY),A
        LD A,7
        LD (SPROWS),A
DSR:    LD HL,(SPPTR)
        LD A,(HL)
        INC HL
        LD (SPPTR),HL
        LD (SPBITS),A
        LD A,(SPX)
        SUB 3
        LD (SPCX),A
        LD A,7
        LD (SPCOLS),A
DSC:    LD A,(SPBITS)
        ADD A,A
        LD (SPBITS),A
        JR NC,DSN
        LD A,(SPCY)
        LD B,A
        LD A,(SPCX)
        LD C,A
        CALL PLOT
DSN:    LD A,(SPCX)
        INC A
        LD (SPCX),A
        LD HL,SPCOLS
        DEC (HL)
        JR NZ,DSC
        LD A,(SPCY)
        INC A
        LD (SPCY),A
        LD HL,SPROWS
        DEC (HL)
        JR NZ,DSR
        RET

TOCELL: RRCA
        RRCA
        RRCA
        AND 0x1F
        RET

; SETATTR: colour all attribute cells touched by the sprite with SPCOL
SETATTR:
        LD A,(SPX)
        SUB 3
        CALL TOCELL
        LD E,A                  ; first column
        LD A,(SPX)
        ADD A,3
        CALL TOCELL
        LD D,A                  ; last column
        LD A,(SPY)
        SUB 3
        CALL TOCELL
        LD B,A                  ; first row
        LD A,(SPY)
        ADD A,3
        CALL TOCELL
        LD C,A                  ; last row
SA1:    LD H,0
        LD L,B
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL               ; row*32
        PUSH DE
        LD D,0
        ADD HL,DE               ; + first column
        LD DE,0x5800
        ADD HL,DE
        POP DE
        LD A,D
        SUB E
        INC A                   ; number of columns
        PUSH BC
        LD B,A
        LD A,(SPCOL)
SA2:    LD (HL),A
        INC HL
        DJNZ SA2
        POP BC
        INC B
        LD A,C
        CP B
        JR NC,SA1               ; while row <= last row
        RET

; ---------------------------------------------------------------------------
;  PLOT: B = y (0..191), C = x (0..255). Clobbers AF,DE,HL
; ---------------------------------------------------------------------------
PLOT:
        LD A,B
        AND 7
        LD H,A
        LD A,B
        RRA
        RRA
        RRA
        AND 0x18
        OR H
        OR 0x40
        LD H,A
        LD A,B
        RLA
        RLA
        AND 0xE0
        LD L,A
        LD A,C
        RRA
        RRA
        RRA
        AND 0x1F
        OR L
        LD L,A
        LD A,C
        AND 7
        LD DE,MASKS
        ADD A,E
        LD E,A
        ADC A,D
        SUB E
        LD D,A
        LD A,(DE)
        OR (HL)
        LD (HL),A
        RET

; ---------------------------------------------------------------------------
;  STATUS TEXT (two character rows at the bottom, using the ROM font)
; ---------------------------------------------------------------------------
DRAWTEXT:
        LD HL,TEMPLATE
        LD DE,TXTBUF
        LD BC,32
        LDIR
        LD A,(SEL)
        OR A
        LD A,62                 ; '>'
        JR NZ,DT1
        LD (TXTBUF),A
        JR DT2
DT1:    LD (TXTBUF+16),A
DT2:    LD A,(CHARGES+2)
        LD HL,TXTBUF+4
        CALL FMTNUM
        LD A,(CHARGES+5)
        LD HL,TXTBUF+20
        CALL FMTNUM
        LD HL,TXTBUF
        LD DE,0x50C0            ; character row 22
        CALL PRINT32
        LD HL,HELPTXT
        LD DE,0x50E0            ; character row 23
        CALL PRINT32
        RET

; FMTNUM: A = signed value, HL -> 3 byte buffer  ("+20", "- 5")
FMTNUM:
        LD B,43                 ; '+'
        OR A
        JP P,FN1
        NEG
        LD B,45                 ; '-'
FN1:    LD (HL),B
        INC HL
        LD B,0
FN2:    CP 10
        JR C,FN3
        SUB 10
        INC B
        JR FN2
FN3:    LD C,A
        LD A,B
        OR A
        LD A,32
        JR Z,FN4
        LD A,B
        ADD A,48
FN4:    LD (HL),A
        INC HL
        LD A,C
        ADD A,48
        LD (HL),A
        RET

; PRINT32: HL -> 32 chars, DE = screen address of column 0 of the row
PRINT32:
        LD B,32
P32A:   PUSH BC
        PUSH DE
        LD A,(HL)
        INC HL
        PUSH HL
        LD L,A
        LD H,0
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        LD BC,FONT
        ADD HL,BC
        LD B,8
P32B:   LD A,(HL)
        LD (DE),A
        INC HL
        INC D
        DJNZ P32B
        POP HL
        POP DE
        POP BC
        INC DE
        DJNZ P32A
        RET

; ---------------------------------------------------------------------------
;  FIELD LINES
; ---------------------------------------------------------------------------
; SETEMIT: decide which charges emit lines -> EMITF[0], EMITF[1]
SETEMIT:
        XOR A
        LD (EMITF),A
        LD (EMITF+1),A
        LD A,(CHARGES+2)
        LD B,A                  ; q0
        LD A,(CHARGES+5)
        LD C,A                  ; q1
        OR B
        RET Z                   ; both zero: nothing to draw
        LD A,B
        OR A
        JR Z,SE_ONLY1
        LD A,C
        OR A
        JR Z,SE_ONLY0
        LD A,B
        XOR C
        JP M,SE_OPP
        LD A,1                  ; same sign: both emit
        LD (EMITF),A
        LD (EMITF+1),A
        RET
SE_OPP: LD A,B
        OR A
        JP P,SE1
        NEG
SE1:    LD D,A                  ; |q0|
        LD A,C
        OR A
        JP P,SE2
        NEG
SE2:    CP D                    ; |q1| ? |q0|
        JR C,SE_ONLY0
        JR NZ,SE_ONLY1
        BIT 7,B                 ; equal: emit from the positive one
        JR Z,SE_ONLY0
SE_ONLY1:
        LD A,1
        LD (EMITF+1),A
        RET
SE_ONLY0:
        LD A,1
        LD (EMITF),A
        RET

DRAWLINES:
        CALL SETEMIT
        XOR A
        LD (CHIDX),A
DL1:    LD A,(CHIDX)
        LD E,A
        LD D,0
        LD HL,EMITF
        ADD HL,DE
        LD A,(HL)
        OR A
        JP Z,DLSKIP
        LD A,(CHIDX)
        LD E,A
        ADD A,A
        ADD A,E
        LD E,A
        LD HL,CHARGES
        ADD HL,DE
        LD A,(HL)
        LD (CX),A
        INC HL
        LD A,(HL)
        LD (CY),A
        INC HL
        LD A,(HL)               ; q
        LD B,0
        OR A
        JP P,DL2
        NEG
        LD B,0x80
DL2:    LD C,A                  ; C = |q| = number of lines
        LD A,B
        LD (DIRNEG),A
        LD A,C
        LD (NLINES),A
        DEC A
        ADD A,A
        LD E,A
        LD D,0
        LD HL,STEPTAB
        ADD HL,DE
        LD E,(HL)
        INC HL
        LD D,(HL)
        LD (STEP16),DE
        LD HL,0
        LD (ANG),HL
DL3:    ; ---- start point = charge + 5px * (cos a, sin a)
        LD A,(ANG+1)
        LD E,A
        LD D,0
        LD HL,SINTAB+64
        ADD HL,DE
        LD A,(HL)               ; cos
        CALL OFFS10
        LD A,(CX)
        LD D,A
        LD E,0x80
        EX DE,HL
        ADD HL,DE
        LD (PX),HL
        LD A,(ANG+1)
        LD E,A
        LD D,0
        LD HL,SINTAB
        ADD HL,DE
        LD A,(HL)               ; sin
        CALL OFFS10
        LD A,(CY)
        LD D,A
        LD E,0x80
        EX DE,HL
        ADD HL,DE
        LD (PY),HL
        LD HL,MAXSTEPS
        LD (STEPS),HL
        CALL TRACELINE
        LD HL,(ANG)
        LD DE,(STEP16)
        ADD HL,DE
        LD (ANG),HL
        LD HL,NLINES
        DEC (HL)
        JR NZ,DL3
DLSKIP: LD A,(CHIDX)
        INC A
        LD (CHIDX),A
        CP 2
        JP NZ,DL1
        RET

; OFFS10: A signed -> HL = A*10  (sign extended)
OFFS10:
        LD L,A
        ADD A,A
        SBC A,A
        LD H,A
        ADD HL,HL               ; *2
        LD D,H
        LD E,L
        ADD HL,HL
        ADD HL,HL               ; *8
        ADD HL,DE               ; *10
        RET

; TRACELINE: follow the field from (PX,PY) [8.8 fixed point]
TRACELINE:
TL1:    CALL KEYSCAN
        JP NZ,ABORTED
        LD A,(PY+1)
        LD B,A
        LD A,(PX+1)
        LD C,A
        CALL PLOT
        CALL FIELD
        RET C
        LD HL,(PX)
        LD DE,(DXV)
        ADD HL,DE
        BIT 7,D
        JR NZ,TLXN
        RET C
        JR TLXK
TLXN:   RET NC
TLXK:   LD (NPX),HL
        LD HL,(PY)
        LD DE,(DYV)
        ADD HL,DE
        BIT 7,D
        JR NZ,TLYN
        RET C
        JR TLYK
TLYN:   RET NC
TLYK:   LD A,H
        CP FIELDH
        RET NC
        LD (NPY),HL
        LD A,(PX+1)             ; plot the midpoint of the step as well
        LD B,A
        LD A,(NPX+1)
        ADD A,B
        RRA
        LD C,A
        LD A,(PY+1)
        LD B,A
        LD A,(NPY+1)
        ADD A,B
        RRA
        LD B,A
        CALL PLOT
        LD HL,(NPX)
        LD (PX),HL
        LD HL,(NPY)
        LD (PY),HL
        LD HL,(STEPS)
        DEC HL
        LD (STEPS),HL
        LD A,H
        OR L
        JR NZ,TL1
        RET

; ---------------------------------------------------------------------------
;  FIELD: direction of E at (PX,PY) -> step vector (DXV,DYV), 8.8 fixed point
;  Carry set = stop (too close to a charge, or zero field)
; ---------------------------------------------------------------------------
FIELD:
        LD HL,CHARGES
        LD IX,BLK0
        CALL CHGCALC
        RET C
        LD HL,CHARGES+3
        LD IX,BLK1
        CALL CHGCALC
        RET C
        LD A,(BLK0+4)           ; align the two weights to a common power of 2
        LD B,A
        LD A,(BLK1+4)
        SUB B
        JR Z,FA1
        JR C,FA0
        LD IX,BLK0
        CALL SHW
        JR FA1
FA0:    NEG
        LD IX,BLK1
        CALL SHW
FA1:    LD HL,(BLK0+2)          ; scale weights so the larger is 64..127
        LD DE,(BLK1+2)
        LD A,H
        OR L
        OR D
        OR E
        JP Z,FAZ
FA2:    LD A,H
        OR D
        JR NZ,FA3
        LD A,L
        OR E
        JP M,FA3
        BIT 6,A
        JR NZ,FA4
        ADD HL,HL
        EX DE,HL
        ADD HL,HL
        EX DE,HL
        JR FA2
FA3:    SRL H
        RR L
        SRL D
        RR E
        JR FA2
FA4:    LD (BLK0+2),HL
        LD (BLK1+2),DE
        LD IX,BLK0              ; Ex = sum of  +-W * dx
        LD A,(IX+0)
        CALL VCOMP
        PUSH HL
        LD IX,BLK1
        LD A,(IX+0)
        CALL VCOMP
        POP DE
        ADD HL,DE
        LD (EXV),HL
        LD IX,BLK0              ; Ey
        LD A,(IX+1)
        CALL VCOMP
        PUSH HL
        LD IX,BLK1
        LD A,(IX+1)
        CALL VCOMP
        POP DE
        ADD HL,DE
        LD (EYV),HL
        LD HL,(EXV)             ; split into magnitude and sign
        CALL ABSHL
        LD (SGNX),A
        PUSH HL
        LD HL,(EYV)
        CALL ABSHL
        LD (SGNY),A
        POP DE                  ; DE=|Ex|  HL=|Ey|
FN_A:   LD A,H
        OR D
        JR NZ,FN_R
        LD A,L
        OR E
        JP Z,FAZ                ; zero field
        JP M,FN_R
        BIT 6,A
        JR NZ,FN_OK
        ADD HL,HL
        EX DE,HL
        ADD HL,HL
        EX DE,HL
        JR FN_A
FN_R:   SRL H
        RR L
        SRL D
        RR E
        JR FN_A
FN_OK:  LD A,E
        LD (MAGX),A
        LD A,L
        LD (MAGY),A
        LD H,0                  ; step = magnitude * 4  (1..2 px)
        LD A,(MAGX)
        LD L,A
        ADD HL,HL
        ADD HL,HL
        LD A,(SGNX)
        LD B,A
        LD A,(DIRNEG)
        XOR B
        CALL NZ,NEGHL
        LD (DXV),HL
        LD H,0
        LD A,(MAGY)
        LD L,A
        ADD HL,HL
        ADD HL,HL
        LD A,(SGNY)
        LD B,A
        LD A,(DIRNEG)
        XOR B
        CALL NZ,NEGHL
        LD (DYV),HL
        OR A                    ; carry clear
        RET
FAZ:    SCF
        RET

NEGHL:  LD A,L
        CPL
        LD L,A
        LD A,H
        CPL
        LD H,A
        INC HL
        RET

; ABSHL: HL = |HL|, A = 0 (was positive) or 0x80 (was negative)
ABSHL:  LD A,H
        AND 0x80
        RET Z
        PUSH AF
        CALL NEGHL
        POP AF
        RET

; SHW: shift W of block (IX) right by A bits
SHW:    OR A
        RET Z
        LD B,A
        LD L,(IX+2)
        LD H,(IX+3)
SHW1:   SRL H
        RR L
        DJNZ SHW1
        LD (IX+2),L
        LD (IX+3),H
        RET

; VCOMP: A = signed d, block IX -> HL = sign(q) * d * W
VCOMP:  LD E,(IX+2)
        LD C,(IX+5)
; SMUL: A = signed d, E = W (0..127), C = 0 / 0x80 (invert sign) -> HL
SMUL:   LD B,A
        XOR C
        LD (SMSIGN),A
        LD A,B
        OR A
        JP P,SM1
        NEG
SM1:    LD H,A
        CALL MUL8
        LD A,(SMSIGN)
        OR A
        RET P
        JP NEGHL

; MUL8: HL = H * E  (unsigned)
MUL8:   LD D,0
        LD L,D
        LD B,8
MU1:    ADD HL,HL
        JR NC,MU2
        ADD HL,DE
MU2:    DJNZ MU1
        RET

; SQABS: A signed -> HL = A*A  via table (|A| <= 128)
SQABS:  OR A
        JP P,SQ1
        NEG
SQ1:    LD L,A
        LD H,0
        ADD HL,HL
        LD DE,SQTAB
        ADD HL,DE
        LD E,(HL)
        INC HL
        LD D,(HL)
        EX DE,HL
        RET

; CHGCALC: HL -> charge (x,y,q), IX -> result block
;   The offset (dx,dy) from the charge centre is computed in 1/128 pixel
;   units, then shifted right by s bits so that both fit in 7 bits
;   (block floating point).   E = q*d/r^3 = q*d'/r'^3 * 2^(-2s)
;   block: +0 dx' +1 dy' (signed, |.|<=127)  +2,3 W = |q|*T
;          +4 exponent e = 3k-2s+16   +5 sign(q) 0/0x80   +6 |q|
;   carry set = too close to this charge (line must stop)
CHGCALC:
        PUSH HL
        INC HL
        INC HL
        LD A,(HL)               ; q
        POP HL
        LD B,0
        OR A
        JP P,CG1
        NEG
        LD B,0x80
CG1:    LD (IX+5),B
        LD (IX+6),A
        OR A
        JR NZ,CG2
        LD (IX+2),A             ; q = 0: no contribution
        LD (IX+3),A
        LD (IX+4),A
        RET                     ; (carry clear)
CG2:    LD A,(PX+1)             ; dx = (PX>>1) - (xi*128+64)
        LD D,A
        LD A,(PX)
        LD E,A
        SRL D
        RR E
        LD A,(HL)               ; xi
        INC HL
        PUSH HL                 ; -> y
        LD H,A
        SRL H
        LD A,0
        RRA                     ; bit 7 = old bit 0 of xi
        OR 64
        LD L,A
        EX DE,HL
        OR A
        SBC HL,DE
        LD (TDX),HL
        POP HL                  ; dy likewise
        LD A,(PY+1)
        LD D,A
        LD A,(PY)
        LD E,A
        SRL D
        RR E
        LD A,(HL)               ; yi
        LD H,A
        SRL H
        LD A,0
        RRA
        OR 64
        LD L,A
        EX DE,HL
        OR A
        SBC HL,DE
        CALL ABSHL
        LD (IX+1),A             ; (temporarily the sign of dy)
        PUSH HL
        LD HL,(TDX)
        CALL ABSHL
        LD (IX+0),A             ; (temporarily the sign of dx)
        POP DE                  ; DE=|dy| HL=|dx|
        LD C,0                  ; C = s
CG3:    LD A,H
        OR D
        JR NZ,CG4
        LD A,L
        OR E
        JP P,CG5
CG4:    SRL H
        RR L
        SRL D
        RR E
        INC C
        JR CG3
CG5:    LD A,(IX+0)             ; apply signs -> signed dx', dy'
        OR A
        LD A,L
        JR Z,CG6
        NEG
CG6:    LD (IX+0),A
        LD A,(IX+1)
        OR A
        LD A,E
        JR Z,CG7
        NEG
CG7:    LD (IX+1),A
        LD A,(IX+0)
        CALL SQABS
        PUSH HL
        LD A,(IX+1)
        CALL SQABS
        POP DE
        ADD HL,DE               ; HL = r'^2   (<= 32258)
        LD A,C                  ; stop when r < about 3 pixels
        CP 2
        RET C                   ; s < 2  : r < ~2.8 px
        JR NZ,CG8
        LD A,H
        CP 0x24                 ; s = 2 : r'^2 < 9216  (r < 3 px)
        RET C
CG8:    LD B,0                  ; normalise r'^2 by pairs of bits -> k
CG9:    LD A,H
        AND 0xC0
        JR NZ,CG10
        ADD HL,HL
        ADD HL,HL
        INC B
        JR CG9
CG10:   LD A,B                  ; e = 3k - 2s + 16
        ADD A,B
        ADD A,B
        SUB C
        SUB C
        ADD A,16
        LD (IX+4),A
        LD A,H
        SUB 64
        LD E,A
        LD D,0
        LD HL,TTAB
        ADD HL,DE
        LD E,(HL)               ; T = 255*(64/mant)^1.5
        LD H,(IX+6)
        CALL MUL8               ; HL = |q| * T
        LD (IX+2),L
        LD (IX+3),H
        OR A
        RET

; ---------------------------------------------------------------------------
;  INITSQ: SQTAB[i] = i*i, i = 0..128
; ---------------------------------------------------------------------------
INITSQ:
        LD HL,SQTAB
        LD DE,0
        LD BC,1
        LD A,129
IS1:    LD (HL),E
        INC HL
        LD (HL),D
        INC HL
        EX DE,HL
        ADD HL,BC
        EX DE,HL
        INC BC
        INC BC
        DEC A
        JR NZ,IS1
        RET

; ---------------------------------------------------------------------------
;  DATA
; ---------------------------------------------------------------------------
MASKS:  DB 128,64,32,16,8,4,2,1

SPRPOS: DB 0x38,0x54,0x92,0xFE,0x92,0x54,0x38
SPRNEG: DB 0x38,0x44,0x82,0xFE,0x82,0x44,0x38
SPRZERO: DB 0x38,0x44,0x82,0x82,0x82,0x44,0x38

TEMPLATE:
        DB " Q1="
        DS 12,32
        DB " Q2="
        DS 12,32
HELPTXT:
        DB "1/2:SEL QAOP:MOVE W/S:CHARGE"
        DS 4,32

STEPTAB:
        DW 0
        DW 32768
        DW 21845
        DW 16384
        DW 13107
        DW 10922
        DW 9362
        DW 8192
        DW 7281
        DW 6553
        DW 5957
        DW 5461
        DW 5041
        DW 4681
        DW 4369
        DW 4096
        DW 3855
        DW 3640
        DW 3449
        DW 3276
        DW 3120
        DW 2978
        DW 2849
        DW 2730
        DW 2621

SINTAB:                         ; 127*sin(2*pi*i/256), plus 64 wrap bytes
        DB 0,3,6,9,12,16,19,22,25,28,31,34,37,40,43,46
        DB 49,51,54,57,60,63,65,68,71,73,76,78,81,83,85,88
        DB 90,92,94,96,98,100,102,104,106,107,109,111,112,113,115,116
        DB 117,118,120,121,122,122,123,124,125,125,126,126,126,127,127,127
        DB 127,127,127,127,126,126,126,125,125,124,123,122,122,121,120,118
        DB 117,116,115,113,112,111,109,107,106,104,102,100,98,96,94,92
        DB 90,88,85,83,81,78,76,73,71,68,65,63,60,57,54,51
        DB 49,46,43,40,37,34,31,28,25,22,19,16,12,9,6,3
        DB 0,253,250,247,244,240,237,234,231,228,225,222,219,216,213,210
        DB 207,205,202,199,196,193,191,188,185,183,180,178,175,173,171,168
        DB 166,164,162,160,158,156,154,152,150,149,147,145,144,143,141,140
        DB 139,138,136,135,134,134,133,132,131,131,130,130,130,129,129,129
        DB 129,129,129,129,130,130,130,131,131,132,133,134,134,135,136,138
        DB 139,140,141,143,144,145,147,149,150,152,154,156,158,160,162,164
        DB 166,168,171,173,175,178,180,183,185,188,191,193,196,199,202,205
        DB 207,210,213,216,219,222,225,228,231,234,237,240,244,247,250,253
        DB 0,3,6,9,12,16,19,22,25,28,31,34,37,40,43,46
        DB 49,51,54,57,60,63,65,68,71,73,76,78,81,83,85,88
        DB 90,92,94,96,98,100,102,104,106,107,109,111,112,113,115,116
        DB 117,118,120,121,122,122,123,124,125,125,126,126,126,127,127,127

TTAB:                           ; 255*(64/m)^1.5 for m = 64..255
        DB 255,249,243,238,233,228,223,218,214,209,205,201,197,193,190,186
        DB 182,179,176,173,170,167,164,161,158,155,153,150,148,146,143,141
        DB 139,137,135,133,131,129,127,125,123,121,120,118,116,115,113,112
        DB 110,109,107,106,105,103,102,101,99,98,97,96,95,93,92,91
        DB 90,89,88,87,86,85,84,83,82,81,81,80,79,78,77,76
        DB 76,75,74,73,73,72,71,70,70,69,68,68,67,66,66,65
        DB 65,64,63,63,62,62,61,60,60,59,59,58,58,57,57,56
        DB 56,55,55,55,54,54,53,53,52,52,51,51,51,50,50,49
        DB 49,49,48,48,48,47,47,47,46,46,45,45,45,44,44,44
        DB 44,43,43,43,42,42,42,41,41,41,41,40,40,40,39,39
        DB 39,39,38,38,38,38,37,37,37,37,36,36,36,36,36,35
        DB 35,35,35,34,34,34,34,34,33,33,33,33,33,32,32,32

; ---------------------------------------------------------------------------
;  VARIABLES
; ---------------------------------------------------------------------------
CHARGES: DB 88,88,20            ; x, y, q   (charge 1)
         DB 168,88,236          ; x, y, q   (charge 2, q = -20)
SEL:    DB 0
EMITF:  DB 0,0
PX:     DW 0
PY:     DW 0
NPX:    DW 0
NPY:    DW 0
DXV:    DW 0
DYV:    DW 0
EXV:    DW 0
EYV:    DW 0
STEPS:  DW 0
ANG:    DW 0
STEP16: DW 0
SGNX:   DB 0
SGNY:   DB 0
MAGX:   DB 0
MAGY:   DB 0
SMSIGN: DB 0
DIRNEG: DB 0
CHIDX:  DB 0
NLINES: DB 0
CX:     DB 0
CY:     DB 0
SPX:    DB 0
SPY:    DB 0
SPCX:   DB 0
SPCY:   DB 0
SPBITS: DB 0
SPROWS: DB 0
SPCOLS: DB 0
SPCOL:  DB 0
SPPTR:  DW 0
TDX:    DW 0
DCNEXT: DW 0
BLK0:   DS 8
BLK1:   DS 8
TXTBUF: DS 32
SQTAB:  DS 258

        END START
