/* Setting numbers, firmware 1.1. Included by editor.s and xblock.s.
 * KEY_: 16-bit keys the capture side reads through getter. SID_: setting ids for sget, aget, facade and the manager. */
 .set KEY_COLOR_PROFILE, 0xf6b1   /* the effective COLOR profile, 1..4 */
 .set KEY_PICTURE_MODE, 0x9481    /* 11 = COLOR, 6 = read KEY_PICTURE_MODE_6 */
 .set KEY_PICTURE_MODE_6, 0x9d11  /* the picture mode when KEY_PICTURE_MODE is 6 */
 .set KEY_NOISE_FILTER, 0x9719    /* stills: NF_* */
 .set KEY_SHARPNESS, 0x8119
 .set KEY_SHADING_COMP, 0x8c21    /* 0 = Off */
 .set KEY_WB_AB, 0x84f9           /* WB fine-tune A-B of a preset */
 .set KEY_WB_GM, 0x9679           /* WB fine-tune G-M of a preset */
 .set KEY_WB_AUTO_AB, 0x1ce9      /* Auto WB's own; the camera reads this or _2 */
 .set KEY_WB_AUTO_AB_2, 0x1d09
 .set KEY_WB_AUTO_GM, 0x1cf9      /* as KEY_WB_AUTO_AB */
 .set KEY_WB_AUTO_GM_2, 0x1d19

 .set NF_OFF, -2                  /* Noise Filter values */
 .set NF_LOW, -1
 .set NF_STANDARD, 0
 .set NF_HIGH, 1

 .set SID_CUSTOM_WB_KELVIN, 107
 .set SID_PICTURE_MODE, 111
 .set SID_FN_LEVER_STILLS, 534    /* the Fn lever's function */
 .set SID_FN_LEVER_MOVIE, 1326
 .set SID_MODE_FAMILY, 897        /* the active family: one of the four ids below */
 .set SID_ART_MODE, 899
 .set SID_CRT_MODE, 900
 .set SID_COLOR_MODE, 901         /* its value: COLOR 1-4, or our films FV0 + j */
 .set SID_MONO_MODE, 988
 .set SID_MODE_DIAL_DONE, 1440    /* written last in every mode-dial change */
 .set SID_WB_MODE_STILLS, 1578
 .set SID_WB_MODE_MOVIE, 1579
 .set SID_ISO, 1701
 .set SID_SUBJECT_DETECTION, 1712
 .set SID_DRIVE, 3265
