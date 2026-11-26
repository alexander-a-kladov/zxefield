; ===========================================================================

;  ELECTRIC FIELD LINES OF TWO POINT CHARGES  -  ZX Spectrum 48K, Z80 asm

;  Assembler: pasmo   (pasmo --tapbas efield.asm efield.tap)

;

;  KEYS

;     1 / 2   select charge 1 or charge 2 (selected one blinks)

;     0       deselect (nothing blinks). The next move / charge change

;             silently re-selects the last selected charge.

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

;   - Changing the selection only rewrites attribute cells (and the '>'
;     marker in the status text); no pixel is redrawn and drawing of the
;     field lines is not interrupted.
; ===========================================================================
