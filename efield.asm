; ===========================================================================
;  ELECTRIC FIELD LINES OF TWO POINT CHARGES  -  ZX Spectrum 48K, Z80 asm
;  Assembler: sjasmplus efield.asm
;
;  KEYS
;     1 / 2   select charge 1 or charge 2 (selected one blinks)
;     H       help page (also shown at start-up; any key leaves it)
;     0       deselect (nothing blinks). The next move / charge change
;             silently re-selects the last selected charge.
;     Q / A   move selected charge up / down
;     O / P   move selected charge left / right
;     W / S   charge  +1 / -1   (range -25 .. +25, holding repeats)
;
;  HOW IT WORKS
;   - The stronger charge sends out 25 field lines, the other one n =
;     round(25*|q|/|q_stronger|) (at least 1), i.e. proportionally fewer.
;   - Each line is traced with small steps along the field direction
;     E = q1*r1/|r1|^3 + q2*r2/|r2|^3   (direction only is needed, so
;     1/r^3 comes from a small table + "floating point" style shifting).
;   - Positive charge: lines are traced along E, negative: against E.
;   - If the charges have opposite signs only the stronger one emits lines
;     (they are the same lines that end on the weaker one). Equal charges
;     of equal sign both emit lines.
;   - While a key is held only the moving charge is erased/redrawn (the old
;     field lines are wiped once, at the first key press). The field lines
;     are drawn only after all keys are released; a key press aborts them.
;   - Line order: first the straight line joining the two charges, then the
;     others alternately on both sides of it (+d, -d, +2d, -2d ...), so the
;     picture is symmetric about the axis.
;   - Charges of equal sign repel, so no line is drawn towards the other
;     charge: with an even line count the lines sit at +-d/2, +-3d/2 ...
;     around the joining axis, with an odd count the first line points
;     straight away from the other charge. Still symmetric about the axis.
;   - Opposite signs: lines of the stronger charge that leave the screen
;     would, in the infinite plane, come back to the weaker charge. Their
;     arrival angles are predicted exactly from the flux function
;       cos(phi) = -1 + |qB|/|qW| * (1 - cos(theta))
;     (no tracing needed; no arrival if the right side exceeds 1) and the
;     weaker charge draws a line in each predicted direction (even if
;     there is just one). If such a line (traced invisibly first) reaches
;     the stronger charge, the lost line of the stronger charge would double
;     it, so that one is erased and only the complete line is kept.
;   - Every line carries arrow heads (1 to 4 per line) pointing in the
;     direction of the electric field E (from + towards -).
;   - When all lines are drawn both charges are redrawn through a disc mask,
;     so line ends never spoil the charge images.
;   - Changing the selection only rewrites attribute cells (and the '>'
;     marker in the status text); no pixel is redrawn and drawing of the
;     field lines is not interrupted.
; ===========================================================================

        DEVICE ZXSPECTRUM48
        ORG 0x8000

; ---- tunable constants ----------------------------------------------------
MOVESTEP EQU 2          ; pixels moved per key scan
XMIN    EQU 6
XMAX    EQU 249
YMIN    EQU 6
YMAX    EQU 168
MAXSTEPS EQU 450        ; maximum steps for one field line
FIELDH  EQU 176         ; field area height (bottom 2 text rows are status)
ARLEN   EQU 5           ; arrow head barb length (pixels)
ARDELTA EQU 20          ; barb angle: +-20/256 turn = +-28 degrees
FONT    EQU 0x3C00      ; ROM font: char c is at FONT + c*8

; ---------------------------------------------------------------------------
START:
        LD SP,0xFF00
        XOR A
        OUT (0xFE),A            ; black border
        CALL INITSQ
        EI
        CALL HELP               ; help page first, any key continues
        CALL CLS
        CALL DRAWCHARGES
        CALL DRAWTEXT
MAIN:
        LD SP,0xFF00
        CALL KEYPROC
        JR NC,MAIN1
        HALT                    ; key active: just pace the loop
        JR MAIN
MAIN1:  LD A,(DONE)
        OR A
        JR NZ,MIDLE
        CALL DRAWLINES          ; keys released: draw the field lines
MIDLE:  HALT
        JR MAIN

ABORTED:                        ; jumped to from deep inside the drawing
        JP MAIN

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
;  KEYSCAN -> A = bit mask of relevant keys held, B bit0 = key '0',
;             B bit1 = key H (help),
;             Z flag set if no relevant key is held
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
KS6:    LD A,0xEF               ; row 0 9 8 7 6
        IN A,(0xFE)
        CPL
        AND 1
        LD B,A                  ; B bit0 = key '0'
        LD A,0xBF               ; row H J K L ENTER
        IN A,(0xFE)
        CPL
        AND 0x10
        JR Z,KS7
        SET 1,B                 ; B bit1 = key H
KS7:    LD A,B
        OR C                    ; Z flag = no relevant key at all
        LD A,C
        RET

; KEYPROC: apply keys to the state. Carry set if a key was handled.
KEYPROC:
        CALL KEYSCAN
        RET Z                   ; (carry is clear here)
        BIT 1,B
        JR Z,KPH
        CALL SHOWHELP           ; key H: help page, then redraw
        SCF
        RET
KPH:    LD C,A
        CALL SELKEYS            ; 1 / 2 / 0 : attributes only
        LD A,C
        AND 0xFC
        RET Z                   ; only selection keys: nothing else to do
        XOR A
        LD (DONE),A
        LD A,(SEL)
        CP 0xFF
        JR NZ,KP2
        LD A,(LASTSEL)          ; nothing selected: silently use the last one
        LD (SEL),A
KP2:    LD A,(SEL)
        LD E,A
        ADD A,A
        ADD A,E                 ; SEL*3
        LD E,A
        LD D,0
        LD HL,CHARGES
        ADD HL,DE               ; HL -> x of selected charge
        LD A,(LINESON)
        OR A
        JR Z,KPE
        XOR A                   ; field lines are on screen: wipe everything once
        LD (LINESON),A
        PUSH HL
        PUSH BC
        CALL CLS
        POP BC
        POP HL
        JR KPM
KPE:    CALL ERASESEL           ; otherwise erase only the selected charge
KPM:    LD D,0                  ; D = "delay needed" flag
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
KP8:    PUSH DE
        CALL DRAWCHARGES
        CALL DRAWTEXT
        POP DE
        LD A,D
        OR A
        JR Z,KP9
        LD B,6                  ; key repeat delay for charge changes
KPD:    HALT
        DJNZ KPD
KP9:    SCF
        RET

; SELKEYS: C = key mask, B bit0 = key '0'.  Handles the selection keys.
;   If the selection changed only attributes + status text are rewritten.
;   Clobbers everything except BC.
SELKEYS:
        PUSH BC
        LD A,(SEL)
        LD D,A                  ; old selection
        BIT 0,C                 ; key 1
        JR Z,SK1
        XOR A
        LD (SEL),A
        LD (LASTSEL),A
SK1:    BIT 1,C                 ; key 2
        JR Z,SK2
        LD A,1
        LD (SEL),A
        LD (LASTSEL),A
SK2:    BIT 0,B                 ; key 0 : deselect
        JR Z,SK3
        LD A,0xFF
        LD (SEL),A
SK3:    LD A,(SEL)
        CP D
        JR Z,SK4                ; unchanged
        LD A,1
        LD (ATONLY),A           ; redraw charges, attributes only
        CALL DRAWCHARGES
        XOR A
        LD (ATONLY),A
        CALL DRAWTEXT
SK4:    POP BC
        RET

; SHOWHELP: show the help page, then restore the normal screen (the field
;   lines are wiped, they are redrawn afterwards by the main loop).
SHOWHELP:
        CALL HELP
        CALL CLS
        CALL DRAWCHARGES
        CALL DRAWTEXT
        XOR A
        LD (LINESON),A
        LD (DONE),A
        RET

; HELP: one screen of text (24 rows x 32 columns, ROM font), waits for a key
HELP:   CALL CLS
        LD HL,HELPSCR
        XOR A
        LD (HROW),A
HP1:    LD A,(HROW)
        LD C,A
        AND 0x18
        OR 0x40
        LD D,A                  ; screen address of text row C
        LD A,C
        AND 7
        RRCA
        RRCA
        RRCA
        LD E,A
        CALL PRINT32            ; (advances HL by 32)
        LD A,(HROW)
        INC A
        LD (HROW),A
        CP 24
        JR NZ,HP1
        LD A,0x46               ; title: bright yellow
        LD B,0
        CALL ROWATTR
        LD A,0x43               ; rule: magenta
        LD B,1
        CALL ROWATTR
        LD B,16                 ; key list: green
HP2:    PUSH BC
        LD A,0x44
        CALL ROWATTR
        POP BC
        INC B
        LD A,B
        CP 19
        JR NZ,HP2
        LD A,0x45               ; author: cyan
        LD B,22
        CALL ROWATTR
HW1:    HALT                    ; wait until all keys are released,
        CALL ANYKEY
        JR NZ,HW1
HW2:    HALT                    ; then for a key press,
        CALL ANYKEY
        JR Z,HW2
HW3:    HALT                    ; and its release
        CALL ANYKEY
        JR NZ,HW3
        RET

; ANYKEY: NZ if any key of the keyboard is pressed
ANYKEY: XOR A
        IN A,(0xFE)
        AND 0x1F
        CP 0x1F
        RET

; ROWATTR: fill the attributes of character row B with A
ROWATTR:
        LD C,A
        LD H,0
        LD L,B
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        LD DE,0x5800
        ADD HL,DE
        LD B,32
RA1:    LD (HL),C
        INC HL
        DJNZ RA1
        RET

; ERASESEL: HL -> selected charge. Wipes its 7x7 box and attribute cells.
ERASESEL:
        PUSH HL
        PUSH BC
        LD A,(HL)
        LD (SPX),A
        INC HL
        LD A,(HL)
        LD (SPY),A
        LD A,1
        LD (PMODE),A            ; PLOT now clears pixels
        LD HL,SPRFULL
        CALL DRAWSPR
        XOR A
        LD (PMODE),A
        LD A,0x47
        LD (SPCOL),A
        CALL SETATTR
        POP BC
        POP HL
        RET

; ---------------------------------------------------------------------------
;  DRAWING THE CHARGES (7x7 sprites + coloured attribute cells)
; ---------------------------------------------------------------------------
DRAWCHARGES:
        LD HL,CHARGES
        XOR A
        LD (DCIDX),A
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
        LD A,(DCIDX)
        CP B
        JR NZ,DC3
        SET 7,C                 ; selected charge blinks
DC3:    LD A,C
        LD (SPCOL),A
        LD A,(ATONLY)
        OR A
        CALL Z,DRAWONE
        CALL SETATTR
        LD HL,(DCNEXT)
        LD A,(DCIDX)
        INC A
        LD (DCIDX),A
        CP 2
        JR NZ,DC1
        RET

; DRAWONE: draw the sprite HL.  If MASKON <> 0 first clear the whole disc of
;   the charge, so that line pixels running into the charge are removed
;   and the sprite is not spoiled by them.
DRAWONE:
        LD A,(MASKON)
        OR A
        JP Z,DRAWSPR
        PUSH HL
        LD A,1
        LD (PMODE),A
        LD HL,SPRDISC
        CALL DRAWSPR
        XOR A
        LD (PMODE),A
        POP HL
        JP DRAWSPR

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
        LD E,A
        LD A,(PMODE)
        OR A
        LD A,E
        JR NZ,PL1
        OR (HL)
        LD (HL),A
        RET
PL1:    CPL                     ; PMODE<>0 : clear the pixel
        AND (HL)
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
        CP 0xFF
        JR Z,DT2                ; nothing selected: no marker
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
        LD A,1
        LD (LINESON),A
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
        XOR A
        CALL PREPCH             ; main lines of charge CHIDX
DL3:    CALL NEXTANG
        CALL LINEFROM
        LD A,(ENDKIND)
        CP 1
        CALL Z,NOTEEXIT         ; line left the screen: predict where it
                                ; would come back to the weaker charge
        LD HL,NLINES
        DEC (HL)
        JR NZ,DL3
        LD A,(EMITF)            ; opposite signs: the weaker charge may have
        LD B,A                  ; an empty region behind it -> add lines
        LD A,(EMITF+1)
        AND B
        JR NZ,DLSKIP            ; (both emit = same sign: nothing to add)
        LD A,(CHIDX)
        XOR 1
        CALL QOF
        OR A
        JR Z,DLSKIP             ; other charge is zero
        LD A,(EXTCNT)
        OR A
        CALL NZ,EXTRAS          ; (also when there is just one extra line)
DLSKIP: LD A,(CHIDX)
        INC A
        LD (CHIDX),A
        CP 2
        JP NZ,DL1
        LD A,1                  ; all lines done: redraw both charges through
        LD (MASKON),A           ; a disc mask, so no line end spoils them
        CALL DRAWCHARGES
        XOR A
        LD (MASKON),A
        INC A
        LD (DONE),A
        RET

; QOF: A = charge index -> A = its q
QOF:    LD E,A
        ADD A,A
        ADD A,E
        ADD A,2
        LD E,A
        LD D,0
        LD HL,CHARGES
        ADD HL,DE
        LD A,(HL)
        RET

; PREPCH: prepare drawing of lines of charge CHIDX.  A = 0: its own lines,
;         A = 1: extra lines (start pointing away from the other charge)
PREPCH:
        LD (XFLAG),A
        OR A
        JR NZ,PC0
        LD (EXTCNT),A           ; (A = 0)
PC0:    LD A,(CHIDX)
        LD E,A
        ADD A,A
        ADD A,E
        LD E,A
        LD D,0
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
        JP P,PC1
        NEG
        LD B,0x80
PC1:    LD C,A                  ; C = |q|
        LD (NBQ),A
        LD A,B
        LD (DIRNEG),A
        ; number of lines  n = round(25 * |q| / max(|q1|,|q2|))
        ;   the stronger charge always sends out 25 lines, the other one
        ;   proportionally fewer (>= 1), so two small charges still give a
        ;   full picture
        LD A,(CHARGES+2)
        OR A
        JP P,PN1
        NEG
PN1:    LD D,A                  ; |q1|
        LD A,(CHARGES+5)
        OR A
        JP P,PN2
        NEG
PN2:    CP D
        JR NC,PN3
        LD A,D                  ; A = max(|q1|,|q2|)
PN3:    LD E,A                  ; E = M
        LD H,C
        PUSH DE
        LD E,25
        CALL MUL8               ; HL = 25*|q|
        POP DE
        LD A,E
        SRL A                   ; M/2 for rounding
        ADD A,L
        LD L,A
        JR NC,PN4
        INC H
PN4:    CALL DIV16              ; HL = (25*|q| + M/2) / M
        LD A,L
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
        CALL AXISANG            ; A = direction of the line joining the charges
        LD (AXIS8),A
        LD H,A
        LD L,0                  ; HL = axis angle (8.8)
        LD A,(XFLAG)
        OR A
        JR NZ,PCA               ; extra lines: plain symmetric lattice, axis first
PC2:    LD A,(EMITF)
        LD B,A
        LD A,(EMITF+1)
        AND B
        JR Z,PCA                ; only one emitter / opposite signs: axis line first
        ; --- same signs: field lines repel, so never draw a line towards the
        ;     other charge.  Keep the pattern symmetric about the axis:
        LD A,(NLINES)
        BIT 0,A
        JR Z,PCE
        LD A,H                  ; odd count: first line points straight AWAY
        ADD A,128               ; from the other charge, others around it
        LD H,A
        JR PCA
PCE:    LD DE,(STEP16)          ; even count: lines at +-d/2, +-3d/2 ...
        SRL D                   ; (none on the axis in either direction)
        RR E
        ADD HL,DE
        LD (ANGP),HL
        LD (ANGN),HL
        XOR A
        LD (TOG),A              ; second line goes to the other side
        JR PCB
PCA:    LD (ANGP),HL
        LD (ANGN),HL
        LD A,1
        LD (TOG),A
PCB:    XOR A
        LD (JCNT),A
        RET

; NEXTANG: next line angle: axis, +d, -d, +2d, -2d ...  -> ANGI
NEXTANG:
        LD A,(JCNT)
        OR A
        JR NZ,NA1
        LD HL,(ANGP)
        JR NA4
NA1:    LD A,(TOG)
        OR A
        JR Z,NA2
        LD HL,(ANGP)
        LD DE,(STEP16)
        ADD HL,DE
        LD (ANGP),HL
        XOR A
        LD (TOG),A
        JR NA4
NA2:    LD HL,(ANGN)
        LD DE,(STEP16)
        OR A
        SBC HL,DE
        LD (ANGN),HL
        LD A,1
        LD (TOG),A
NA4:    LD DE,0x80              ; round to nearest index (keeps symmetry)
        ADD HL,DE
        LD A,H
        LD (ANGI),A
        LD HL,JCNT
        INC (HL)
        RET

; LINEFROM: trace one line from charge (CX,CY) at angle ANGI
LINEFROM:
        LD A,(ANGI)             ; start point = charge + 5px * (cos a, sin a)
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
        LD A,(ANGI)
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
        JP TRACELINE

; REC: append (PX,PY) to the path buffer
REC:    LD HL,(NPTS)
        ADD HL,HL
        ADD HL,HL
        LD DE,PATH
        ADD HL,DE
        EX DE,HL
        LD HL,PX                ; PX and PY are consecutive
        LD BC,4
        LDIR
        LD HL,(NPTS)
        INC HL
        LD (NPTS),HL
        RET

; ARROWS: put arrow heads on the line just traced (path in PATH, NPTS points).
;   k = 1 + NPTS/90 arrows (max 4), at (2j+1)/(2k) of the path.  The arrow
;   points along the electric field E: along the trace direction if the line
;   was traced from a positive charge, against it for a negative one.
ARROWS: LD HL,(NPTS)
        LD A,H
        OR A
        JR NZ,AR0
        LD A,L
        CP 12
        RET C                   ; too short for an arrow
AR0:    LD E,90
        CALL DIV16
        INC L                   ; k = 1 + N/90
        LD A,L
        CP 5
        JR C,AR1
        LD A,4
AR1:    LD (ARK),A
        XOR A
        LD (ARJ),A
AR2:    LD A,(ARJ)
        ADD A,A
        INC A                   ; 2j+1
        LD B,A
        LD DE,(NPTS)
        LD HL,0
AR3:    ADD HL,DE
        DJNZ AR3                ; HL = (2j+1)*N
        LD A,(ARK)
        ADD A,A
        LD E,A
        CALL DIV16              ; HL = (2j+1)*N / (2k)
        LD (ARIDX),HL
        CALL DRAWARROW
        LD HL,ARJ
        INC (HL)
        LD A,(ARK)
        LD B,A
        LD A,(ARJ)
        CP B
        JR C,AR2
        RET

; DRAWARROW: arrow head at path point ARIDX
DRAWARROW:
        LD HL,(ARIDX)           ; direction from point idx-2 to idx+2
        DEC HL
        DEC HL
        ADD HL,HL
        ADD HL,HL
        LD DE,PATH
        ADD HL,DE
        PUSH HL
        LD DE,16
        ADD HL,DE
        LD E,(HL)
        INC HL
        LD D,(HL)
        INC HL
        LD C,(HL)
        INC HL
        LD B,(HL)               ; DE = X(idx+2)  BC = Y(idx+2)
        POP HL
        LD A,E
        SUB (HL)
        LD E,A
        INC HL
        LD A,D
        SBC A,(HL)
        LD D,A
        INC HL
        LD A,C
        SUB (HL)
        LD C,A
        INC HL
        LD A,B
        SBC A,(HL)
        LD B,A                  ; DE = dx   BC = dy
        LD H,D
        LD L,E
        LD D,B
        LD E,C
        CALL ANGLEOF            ; A = direction of travel
        LD C,A
        LD A,(DIRNEG)
        OR A
        LD A,C
        JR Z,DA1
        ADD A,128               ; traced against E: E points the other way
DA1:    LD (ARANG),A
        LD HL,(ARIDX)           ; tip of the arrow = path point idx
        ADD HL,HL
        ADD HL,HL
        LD DE,PATH
        ADD HL,DE
        LD E,(HL)
        INC HL
        LD D,(HL)
        INC HL
        LD (TIPX),DE
        LD E,(HL)
        INC HL
        LD D,(HL)
        LD (TIPY),DE
        LD A,(TIPY+1)
        LD B,A
        LD A,(TIPX+1)
        LD C,A
        CALL PLOT
        LD A,(ARANG)
        ADD A,128+ARDELTA
        CALL BARB
        LD A,(ARANG)
        ADD A,128-ARDELTA
        ; (falls into BARB)

; BARB: A = direction (angle index); draw ARLEN pixels from the tip
BARB:   LD C,A
        ADD A,64
        LD E,A
        LD D,0
        LD HL,SINTAB
        ADD HL,DE
        LD A,(HL)               ; cos
        CALL SEX2
        LD (BSX),HL
        LD E,C
        LD D,0
        LD HL,SINTAB
        ADD HL,DE
        LD A,(HL)               ; sin
        CALL SEX2
        LD (BSY),HL
        LD HL,(TIPX)
        LD (CURX),HL
        LD HL,(TIPY)
        LD (CURY),HL
        LD B,ARLEN
BA1:    PUSH BC
        LD HL,(CURX)
        LD DE,(BSX)
        CALL ADDCHK
        JR C,BA2
        LD (CURX),HL
        LD HL,(CURY)
        LD DE,(BSY)
        CALL ADDCHK
        JR C,BA2
        LD A,H
        CP FIELDH
        JR NC,BA2
        LD (CURY),HL
        LD A,(CURY+1)
        LD B,A
        LD A,(CURX+1)
        LD C,A
        CALL PLOT
        POP BC
        DJNZ BA1
        RET
BA2:    POP BC
        RET

; SEX2: A signed -> HL = 2*A
SEX2:   LD L,A
        ADD A,A
        SBC A,A
        LD H,A
        ADD HL,HL
        RET

; ADDCHK: HL = HL + DE (DE signed); carry set if HL left 0..65535
ADDCHK: ADD HL,DE
        BIT 7,D
        JR NZ,AC1
        RET
AC1:    CCF
        RET

; ANGLEOF: HL = dx, DE = dy (signed 16) -> A = angle index 0..255 (64 = +90)
;   Bisection on the sign of  dy*cos(a) - dx*sin(a)  over a half turn.
ANGLEOF:
AO1:    LD A,L                  ; scale both to 8 bit
        RLA
        SBC A,A
        CP H
        JR NZ,AO2
        LD A,E
        RLA
        SBC A,A
        CP D
        JR Z,AO3
AO2:    SRA H
        RR L
        SRA D
        RR E
        JR AO1
AO3:    LD A,L
        CP 0x80
        JR NZ,AO3A
        INC A
AO3A:   LD (AXDX),A
        LD A,E
        CP 0x80
        JR NZ,AO3B
        INC A
AO3B:   LD (AXDY),A
        LD B,0                  ; B = offset
        OR A
        JP P,AO4                ; dy >= 0 : upper half plane
        LD A,(AXDX)
        NEG
        LD (AXDX),A
        LD A,(AXDY)
        NEG
        LD (AXDY),A
        LD B,128                ; lower half: solve for -v, add 180 degrees
AO4:    LD A,B
        LD (AXBA),A
        XOR A
        LD (AXLO),A
        LD A,128
        LD (AXHI),A
AO5:    LD A,(AXLO)
        LD B,A
        LD A,(AXHI)
        ADD A,B
        RRA
        LD (AXMID),A
        LD E,A
        LD D,0
        LD HL,SINTAB+64
        ADD HL,DE
        LD E,(HL)               ; cos(mid)
        LD A,(AXDY)
        CALL SMUL2              ; dy*cos
        PUSH HL
        LD A,(AXMID)
        LD E,A
        LD D,0
        LD HL,SINTAB
        ADD HL,DE
        LD E,(HL)               ; sin(mid)
        LD A,(AXDX)
        CALL SMUL2              ; dx*sin
        POP DE
        EX DE,HL
        OR A
        SBC HL,DE               ; f = dy*cos - dx*sin
        LD A,(AXMID)
        BIT 7,H
        JR NZ,AO6
        LD (AXLO),A             ; mid <= theta
        JR AO7
AO6:    LD (AXHI),A             ; mid > theta
AO7:    LD A,(AXHI)
        LD B,A
        LD A,(AXLO)
        INC A
        CP B
        JR NZ,AO5
        LD A,(AXLO)
        LD B,A
        LD A,(AXBA)
        ADD A,B
        RET

; NOTEEXIT: a line of the stronger charge just left the screen.  In the
;   infinite plane it would come back and end on the weaker charge W.  The
;   field lines of two point charges are level curves of the flux function
;       psi = qB*cos(aB) + qW*cos(aW)       (a = angle from the axis B->W)
;   A line leaving B at angle theta from the axis therefore arrives at W at
;   the angle phi (seen from W, measured from the axis B->W) given by
;       cos(phi) = -1 + (|qB|/|qW|) * (1 - cos(theta))
;   If the right hand side is > 1 the line escapes to infinity and never
;   comes back.  Otherwise the absolute direction (on the same side of the
;   axis as theta) is stored in EXTLIST; EXTRAS later draws a line from W
;   in that direction, i.e. the missing continuation of the lost line.
NOTEEXIT:
        LD A,(EMITF)
        LD B,A
        LD A,(EMITF+1)
        AND B
        RET NZ                  ; same signs: nothing to predict
        LD A,(CHIDX)
        XOR 1
        CALL QOF
        OR A
        RET Z                   ; other charge is zero
        JP P,NE1
        NEG
NE1:    LD (NWQ),A              ; |qW|
        LD A,(AXIS8)
        LD C,A
        LD A,(ANGI)
        SUB C
        LD (NEOFF),A            ; signed offset of this line from the axis
        JP P,NE2
        NEG
NE2:    LD L,A                  ; A = theta (0..128)
        LD H,0
        ADD HL,HL
        LD DE,COS16
        ADD HL,DE
        LD E,(HL)
        INC HL
        LD D,(HL)               ; DE = 32767*cos(theta)  (signed 16 bit)
        LD HL,32767
        OR A
        SBC HL,DE
        EX DE,HL                ; DE = u = 32767*(1-cos(theta))   0..65534
        LD A,(NBQ)              ; C:HL = |qB| * u   (24 bit)
        LD B,8
        LD HL,0
        LD C,0
NM1:    ADD HL,HL
        RL C
        RLCA
        JR NC,NM2
        ADD HL,DE
        JR NC,NM2
        INC C
NM2:    DJNZ NM1
        LD A,(NWQ)              ; C:HL = C:HL / |qW|   (24 bit / 8 bit)
        LD E,A
        LD B,24
        XOR A
ND1:    ADD HL,HL
        RL C
        RLA
        CP E
        JR C,ND2
        SUB E
        INC L
ND2:    DJNZ ND1
        LD A,C
        OR A
        RET NZ                  ; quotient >= 65536: escapes to infinity
        LD DE,65535
        OR A
        SBC HL,DE
        RET NC                  ; quotient >= 65535 (> 2*32767): escapes
        ADD HL,DE               ; HL = t = r*32767*(1-cos(theta))  (0..65534)
        LD DE,32767
        OR A
        SBC HL,DE               ; HL = 32767*cos(phi)  (signed)
        LD A,H
        XOR 0x80
        LD B,A
        LD C,L                  ; BC = target in offset binary
        XOR A
        LD (NEAI),A
        LD HL,COS16
NE3:    LD E,(HL)               ; find phi = first angle with cos(phi) <= target
        INC HL
        LD D,(HL)
        INC HL
        LD A,D
        XOR 0x80
        LD D,A
        PUSH HL
        LD H,B
        LD L,C
        OR A
        SBC HL,DE               ; target - cos
        POP HL
        JR NC,NE4A              ; target >= cos(a): found
        LD A,(NEAI)
        INC A
        LD (NEAI),A
        CP 128
        JR C,NE3
NE4A:   LD A,(NEAI)
        LD C,A                  ; C = phi (0..128)
NE4:    LD A,(AXIS8)            ; absolute direction = axis +- phi
        LD B,A
        LD A,(NEOFF)
        OR A
        LD A,B
        JP M,NE5
        ADD A,C
        JR NE6
NE5:    SUB C
NE6:    LD C,A
        LD A,(EXTCNT)
        CP 32
        RET NC
        LD E,A
        LD D,0
        LD HL,EXTLIST
        ADD HL,DE
        LD (HL),C               ; direction at which it arrives at W
        LD HL,EXTBLIST
        ADD HL,DE
        LD A,(ANGI)
        LD (HL),A               ; direction at which it left B
        LD HL,EXTCNT
        INC (HL)
        RET

; DIV16: HL = HL / E  (E <> 0)
DIV16:  XOR A
        LD B,16
DV1:    ADD HL,HL
        RLA
        CP E
        JR C,DV2
        SUB E
        INC L
DV2:    DJNZ DV1
        RET

; SETCTX: A = charge index -> CX, CY and DIRNEG for tracing lines of it
SETCTX: LD E,A
        ADD A,A
        ADD A,E
        LD E,A
        LD D,0
        LD HL,CHARGES
        ADD HL,DE
        LD A,(HL)
        LD (CX),A
        INC HL
        LD A,(HL)
        LD (CY),A
        INC HL
        LD A,(HL)
        AND 0x80
        LD (DIRNEG),A
        RET

; EXTRAS: opposite signs.  Draw the predicted continuations (see NOTEEXIT)
;   from the weaker charge W, one line per predicted direction (also a single one).
;   Each line is first traced invisibly.  If it ends on the stronger charge B
;   the whole field line fits on the screen, so the line of B that "left the
;   screen" only did so because of tracing errors and would double it: that
;   line of B is erased (its first part near B is kept, the new line covers
;   it) and the complete line from W is drawn.  Otherwise both are kept.
EXTRAS:
        LD A,(CHIDX)
        LD (BIDX),A             ; stronger charge
        XOR 1
        LD (WIDX),A             ; weaker charge
        XOR A
        LD (EXI),A
EX1:    LD A,(WIDX)
        CALL SETCTX
        LD A,(EXI)
        LD E,A
        LD D,0
        LD HL,EXTLIST
        ADD HL,DE
        LD A,(HL)
        LD (ANGI),A
        LD A,1
        LD (DRY),A
        CALL LINEFROM           ; invisible trial run from W
        XOR A
        LD (DRY),A
        LD A,(ENDKIND)
        OR A
        JR NZ,EX2               ; left the screen: keep both lines
        LD A,(BIDX)             ; reached B: erase the doubled line of B
        CALL SETCTX
        LD A,(EXI)
        LD E,A
        LD D,0
        LD HL,EXTBLIST
        ADD HL,DE
        LD A,(HL)
        LD (ANGI),A
        LD A,16
        LD (SKIPN),A
        LD A,1
        LD (PMODE),A
        CALL LINEFROM
        XOR A
        LD (PMODE),A
        LD A,(WIDX)
        CALL SETCTX
EX2:    LD A,(EXI)
        LD E,A
        LD D,0
        LD HL,EXTLIST
        ADD HL,DE
        LD A,(HL)
        LD (ANGI),A
        CALL LINEFROM           ; draw the line from W
        LD A,(EXI)
        INC A
        LD (EXI),A
        LD HL,EXTCNT
        CP (HL)
        JR C,EX1
        RET

; AXISANG: emitter CHIDX -> A = angle index (0..255, 64 = +90deg) of the
;   direction from the emitter to the other charge. Brute force: the angle
;   whose unit vector has the smallest cross product with (dx,dy) and a
;   positive dot product.
AXISANG:
        LD A,(CHIDX)
        LD E,A
        ADD A,A
        ADD A,E
        LD E,A
        LD D,0
        LD HL,CHARGES
        ADD HL,DE
        PUSH HL                 ; emitter
        LD A,(CHIDX)
        XOR 1
        LD E,A
        ADD A,A
        ADD A,E
        LD E,A
        LD D,0
        LD HL,CHARGES
        ADD HL,DE               ; other charge
        POP DE
        LD A,(DE)
        LD C,A
        LD A,(HL)
        SUB C
        LD C,A
        SBC A,A
        LD B,A                  ; BC = dx (signed 16)
        INC HL
        INC DE
        LD A,(DE)
        LD E,A
        LD A,(HL)
        SUB E
        LD L,A
        SBC A,A
        LD H,A                  ; HL = dy
        LD D,H
        LD E,L                  ; DE = dy
        LD H,B
        LD L,C                  ; HL = dx
AX1:    LD A,L                  ; shift both right until both fit in 8 bits
        RLA
        SBC A,A
        CP H
        JR NZ,AX2
        LD A,E
        RLA
        SBC A,A
        CP D
        JR Z,AX3
AX2:    SRA H
        RR L
        SRA D
        RR E
        JR AX1
AX3:    LD A,L
        LD (AXDX),A
        LD A,E
        LD (AXDY),A
        LD HL,0xFFFF
        LD (AXBEST),HL
        XOR A
        LD (AXBA),A
        LD (AXA),A
AX4:    LD A,(AXA)
        LD E,A
        LD D,0
        LD HL,SINTAB
        ADD HL,DE
        LD A,(HL)
        LD (AXS),A
        LD HL,SINTAB+64
        ADD HL,DE
        LD A,(HL)
        LD (AXC),A
        LD A,(AXS)              ; cross = dx*sin - dy*cos
        LD E,A
        LD A,(AXDX)
        CALL SMUL2
        PUSH HL
        LD A,(AXC)
        LD E,A
        LD A,(AXDY)
        CALL SMUL2
        POP DE
        EX DE,HL
        OR A
        SBC HL,DE
        CALL ABSHL
        LD DE,(AXBEST)
        PUSH HL
        OR A
        SBC HL,DE
        POP HL
        JR NC,AX6               ; not better
        PUSH HL
        LD A,(AXC)              ; dot = dx*cos + dy*sin
        LD E,A
        LD A,(AXDX)
        CALL SMUL2
        PUSH HL
        LD A,(AXS)
        LD E,A
        LD A,(AXDY)
        CALL SMUL2
        POP DE
        ADD HL,DE
        POP DE                  ; DE = |cross|
        LD A,H
        OR L
        JR Z,AX6
        BIT 7,H
        JR NZ,AX6               ; dot <= 0: wrong half plane
        LD (AXBEST),DE
        LD A,(AXA)
        LD (AXBA),A
AX6:    LD HL,AXA
        INC (HL)
        JR NZ,AX4
        LD A,(AXBA)
        RET

; SMUL2: HL = A * E  (both signed, |values| <= 128)
SMUL2:  LD B,A
        XOR E
        LD (SMSIGN),A
        LD A,B
        OR A
        JP P,SM2
        NEG
SM2:    LD H,A
        LD A,E
        OR A
        JP P,SM3
        NEG
SM3:    LD E,A
        CALL MUL8
        LD A,(SMSIGN)
        OR A
        RET P
        JP NEGHL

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
        LD HL,0
        LD (NPTS),HL
        CALL TRACE0
        LD A,(DRY)
        OR A
        RET NZ                  ; (no arrows in an invisible trial run)
        JP ARROWS

TRACE0: XOR A
        LD (ENDKIND),A          ; 0 = reached a charge / null point
TL1:    CALL KEYSCAN
        JR Z,TL1A
        LD C,A
        AND 0xFC
        JP NZ,ABORTED           ; move / charge key: stop drawing
        BIT 1,B
        JP NZ,ABORTED           ; help key: stop drawing
        CALL SELKEYS            ; selection keys do not interrupt the drawing
TL1A:
        CALL REC                ; remember the path (for the arrow heads)
        LD A,(PY+1)
        LD B,A
        LD A,(PX+1)
        LD C,A
        CALL PLOTD
        CALL FIELD
        RET C
        LD HL,(PX)
        LD DE,(DXV)
        ADD HL,DE
        BIT 7,D
        JR NZ,TLXN
        JR C,TLEXIT
        JR TLXK
TLXN:   JR NC,TLEXIT
TLXK:   LD (NPX),HL
        LD HL,(PY)
        LD DE,(DYV)
        ADD HL,DE
        BIT 7,D
        JR NZ,TLYN
        JR C,TLEXIT
        JR TLYK
TLYN:   JR NC,TLEXIT
TLYK:   LD A,H
        CP FIELDH
        JR NC,TLEXIT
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
        CALL PLOTD
        LD HL,(NPX)
        LD (PX),HL
        LD HL,(NPY)
        LD (PY),HL
        LD HL,(STEPS)
        DEC HL
        LD (STEPS),HL
        LD A,H
        OR L
        JP NZ,TL1
        LD A,2
        LD (ENDKIND),A          ; 2 = ran out of steps
        RET

TLEXIT: LD A,1
        LD (ENDKIND),A          ; 1 = left the screen
        RET

; PLOTD: PLOT, except
;   DRY <> 0   : invisible trial run, nothing is plotted
;   PMODE <> 0 : erasing a line; the first SKIPN plots are skipped so that the
;                shared start region next to the charge is left alone
PLOTD:  LD A,(DRY)
        OR A
        RET NZ
        LD A,(PMODE)
        OR A
        JP Z,PLOT
        LD A,(SKIPN)
        OR A
        JP Z,PLOT
        DEC A
        LD (SKIPN),A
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
SPRFULL: DB 0xFE,0xFE,0xFE,0xFE,0xFE,0xFE,0xFE
SPRDISC: DB 0x38,0x7C,0xFE,0xFE,0xFE,0x7C,0x38     ; filled circle (mask)

TEMPLATE:
        DB " Q1="
        DS 4,32
        DB "H:HELP"
        DS 2,32
        DB " Q2="
        DS 6,32
        DB "@csg26"
HELPSCR:                        ; the help page, 24 rows of 32 characters
        DB " E-FIELD OF TWO-CHARGES @csg 26 "
        DB "================================"
        DB "Two point charges Q1 and Q2 with"
        DB "values -25..+25 create a field E"
        DB "                                "
        DB "A field line follows E at each  "
        DB "point. It starts on a + charge  "
        DB "and ends on a - charge. Arrows  "
        DB "show the direction of E; close  "
        DB "lines mean a stronger field.    "
        DB "The stronger charge sends out 25"
        DB "lines, the weaker one fewer, in "
        DB "proportion to its value.        "
        DB "Lines leaving the screen are    "
        DB "continued from the other charge."
        DB "                                "
        DB "1 2  select charge   0  none    "
        DB "Q A up/down  O P left/right     "
        DB "W S  charge +1/-1    H  help    "
        DB "Lines are drawn after the keys  "
        DB "are released; a key stops them. "
        DB "                                "
        DB "Written by Claude (Anthropic).  "
        DB "   Press any key to continue    "

HELPTXT:
        DB "1/2:SEL 0:NONE QAOP:MOVE W/S:CHG"
        DS 32-($-HELPTXT),32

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

COS16:                          ; 32767*cos(2*pi*i/256), i = 0..128
        DW 32767
        DW 32757
        DW 32728
        DW 32678
        DW 32609
        DW 32521
        DW 32412
        DW 32285
        DW 32137
        DW 31971
        DW 31785
        DW 31580
        DW 31356
        DW 31113
        DW 30852
        DW 30571
        DW 30273
        DW 29956
        DW 29621
        DW 29268
        DW 28898
        DW 28510
        DW 28105
        DW 27683
        DW 27245
        DW 26790
        DW 26319
        DW 25832
        DW 25329
        DW 24811
        DW 24279
        DW 23731
        DW 23170
        DW 22594
        DW 22005
        DW 21403
        DW 20787
        DW 20159
        DW 19519
        DW 18868
        DW 18204
        DW 17530
        DW 16846
        DW 16151
        DW 15446
        DW 14732
        DW 14010
        DW 13279
        DW 12539
        DW 11793
        DW 11039
        DW 10278
        DW 9512
        DW 8739
        DW 7962
        DW 7179
        DW 6393
        DW 5602
        DW 4808
        DW 4011
        DW 3212
        DW 2410
        DW 1608
        DW 804
        DW 0
        DW 64732
        DW 63928
        DW 63126
        DW 62324
        DW 61525
        DW 60728
        DW 59934
        DW 59143
        DW 58357
        DW 57574
        DW 56797
        DW 56024
        DW 55258
        DW 54497
        DW 53743
        DW 52997
        DW 52257
        DW 51526
        DW 50804
        DW 50090
        DW 49385
        DW 48690
        DW 48006
        DW 47332
        DW 46668
        DW 46017
        DW 45377
        DW 44749
        DW 44133
        DW 43531
        DW 42942
        DW 42366
        DW 41805
        DW 41257
        DW 40725
        DW 40207
        DW 39704
        DW 39217
        DW 38746
        DW 38291
        DW 37853
        DW 37431
        DW 37026
        DW 36638
        DW 36268
        DW 35915
        DW 35580
        DW 35263
        DW 34965
        DW 34684
        DW 34423
        DW 34180
        DW 33956
        DW 33751
        DW 33565
        DW 33399
        DW 33251
        DW 33124
        DW 33015
        DW 32927
        DW 32858
        DW 32808
        DW 32779
        DW 32769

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
SEL:    DB 0                    ; 0,1 or 0xFF = none
LASTSEL: DB 0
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
ANGP:   DW 0
ANGN:   DW 0
ANGI:   DB 0
TOG:    DB 0
JCNT:   DB 0
DONE:   DB 0
LINESON: DB 0
PMODE:  DB 0
AXDX:   DB 0
AXDY:   DB 0
AXS:    DB 0
AXC:    DB 0
AXA:    DB 0
AXBA:   DB 0
AXBEST: DW 0
STEP16: DW 0
SGNX:   DB 0
SGNY:   DB 0
MAGX:   DB 0
MAGY:   DB 0
SMSIGN: DB 0
DIRNEG: DB 0
CHIDX:  DB 0
DCIDX:  DB 0
ENDKIND: DB 0
XFLAG:  DB 0
AXIS8:  DB 0
NBQ:    DB 0
NWQ:    DB 0
NEOFF:  DB 0
NEAI:   DB 0
EXTCNT: DB 0
EXTLIST: DS 32
EXTBLIST: DS 32
BIDX:   DB 0
WIDX:   DB 0
EXI:    DB 0
DRY:    DB 0
NPTS:   DW 0
ARK:    DB 0
ARJ:    DB 0
ARIDX:  DW 0
ARANG:  DB 0
TIPX:   DW 0
TIPY:   DW 0
CURX:   DW 0
CURY:   DW 0
BSX:    DW 0
BSY:    DW 0
AXLO:   DB 0
AXHI:   DB 0
AXMID:  DB 0
SKIPN:  DB 0
ATONLY: DB 0
MASKON: DB 0
HROW:   DB 0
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
PATH:   DS 4*(MAXSTEPS+2)       ; traced path of the current line
SQTAB:  DS 258
END:
        
        SAVESNA "efield.sna", START
        SAVEBIN "efield.bin",START,END - START

; ---- tape file for a real Spectrum: BASIC loader + code block --------------------------
; 10 BORDER 0: PAPER 0: INK 7: CLEAR 32767: CLS
; 20 PRINT "ZX BIG INTEGER CALCULATOR": LOAD "" CODE
; 30 RANDOMIZE USR 32768
; CLEAR 32767 keeps BASIC away from $8000-$FFFF (variables, code, programs).
; The loader is assembled at $6000 only to be written into the tape file.
        ORG     #6000
BasicStart:
        DB      0,10                                    ; line 10 (number is stored high byte first)
        DW      Bas10End-Bas10
Bas10:
        DB      #E7,"0",#0E,0,0,0,0,0,":"               ; BORDER 7:
        DB      #DA,"0",#0E,0,0,0,0,0,":"               ; PAPER 7:
        DB      #D9,"7",#0E,0,0,7,0,0,":"               ; INK 0:
        DB      #FD,"32767",#0E,0,0,#FF,#7F,0,":"       ; CLEAR 32767:
        DB      #FB,13                                  ; CLS
Bas10End:
        DB      0,20
        DW      Bas20End-Bas20
Bas20:
        DB      #F5,'"',"ZX BIG INTEGER CALCULATOR",'"',":"   ; PRINT "...":
        DB      #EF,'"','"',#AF,13                      ; LOAD "" CODE
Bas20End:
        DB      0,30
        DW      Bas30End-Bas30
Bas30:
        DB      #F9,#C0,"32768",#0E,0,0,0,#80,0,13      ; RANDOMIZE USR 32768
Bas30End:
BasicEnd:
        EMPTYTAP "efield.tap"
        SAVETAP  "efield.tap",BASIC,"EFIELD2C",BasicStart,BasicEnd-BasicStart,10
        SAVETAP  "efield.tap",CODE,"EFIELD2C",START,END-START,START
