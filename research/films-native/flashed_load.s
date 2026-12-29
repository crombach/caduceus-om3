/* The flashed part of the #203 prototype that sits in section 2's tail (flashed.py, EXT2). A test build, not for use. */
 .text

/* Video and the last COLOR (1111). One stored slot holds it for every shooting mode: each switch saves the current value
 * there and loads it back for the new mode. Video knows COLOR 1 to 4 only, and its start stalls on a film's number
 * (camera, 2026-12-29). The camera also loads a list at its start, before the card code is in, so this is flashed,
 * in section 2's tail: the hook site and the stock reads it calls are in section 2, so it is in whenever they are.
 * A load into video gives VIDEO_COLOR in place of a film's number, and a load into any other mode gives the film's
 * number back while the picture mode (STORED_MODE, one for all modes) is a film. */
 .set LAST_COLOR_ID, 1111
 .set VIDEO_COLOR, 1               /* COLOR 1, the profile whose settings the films use */
 .set STORED_MODE, 2149            /* the picture mode: a film's in video too, where 111 and 903 read COLOR 1 */
 .set LIST_KEY, -8                 /* the shooting mode (setting 26) of the list being loaded, from a2 */
 .set VIDEO_MODE_1, 76             /* stock's video shooting modes, as its own tests have them (0x60456d17) */
 .set VIDEO_MODE_2, 77
 .set VIDEO_MODE_3, 89
 .set VIDEO_MODE_4, 90

/* video_load: in place of 0x60404a20's call of the stored-set read 0x604197e2 (d0 id, d1 set -> d0), at 0x60404a58:
 * a3 = the list entry {id, set}, a2 = its table entry + 8. `call video_load,[d2],8`, as the read. */
 .global video_load
video_load:
 call bank_get,[d2],8
 movhu (a3),d1
 cmp LAST_COLOR_ID,d1
 bne 9f
 movhu (LIST_KEY,a2),d1
 cmp VIDEO_MODE_1,d1
 beq 1f
 cmp VIDEO_MODE_2,d1
 beq 1f
 cmp VIDEO_MODE_3,d1
 beq 1f
 cmp VIDEO_MODE_4,d1
 bne 2f
1:
 mov d0,d1
 add -FIRST_COLOR,d1
 cmp LAST_PM-FIRST_PM+1,d1
 bcc 9f
 mov VIDEO_COLOR,d0
 bra 9f
2:
 mov d0,d2
 mov STORED_MODE,d0
 call current_get,[],4
 add -FIRST_PM,d0
 cmp LAST_PM-FIRST_PM+1,d0
 bcs 3f
 mov d2,d0
 bra 9f
3:
 add FIRST_COLOR,d0
9:
 ret [d2],8
