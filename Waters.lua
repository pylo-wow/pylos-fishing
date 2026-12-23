-- The waters of the zone maps, made from the terrain files of the game (build 1.60.1.71542); not written by hand.
-- [map] = { zone = its area, cols, rows = the grid, wide, tall = yards, then for each water: its area (negative: the sea), its
-- shape }. A shape is a row of pieces (down from the piece before, left, width, height); WaterMap.lua reads it.

local _, fm = ...
fm.waters = {}
fm.waters[1413] = { zone = 17, cols = 1002, rows = 668, wide = 10133, tall = 6756, -- The Barrens
    -2319, "tIy,-&&y&:**y&=&&y&@&&y&C&&y&D$$y&G&&x~N&&x~U''x~X&&x~`&&x~p&&x~r$&&x~r%$$x{r+&&x{r1&&x{r5''x{se&&xxsh))xusk$$xtsl&&xqso)",
    -391, "sfxB%$$xA($$xA)$$x?+$$x>,$$x=.$$x85$$x86$$x75$$x58$$x5:%%x5;$$x59&#xL$$&x5:$$x5;$$x5:''x5;$#xQ%$#xV$$$x5<$#xQ&$#xU%$$x5=$#xP*$$x5F%$xY%$$x5N&&x5O%%x5P$$x*^$$x*`$$x+_%%x,^$$x-]$$x/Z&&x0Y$$x0]$$x2%$#x8T%%x:($#xEK&$x;'$$x:($$x:'$#xFJ$$x8&&#xHK&&x8'$#xLJ&&xLQ''xLT&&xE[&&x8m((x:k$$xAd$$xBA%#xn7&%xAB$$xA>%#xt1)%x@?$$x?=$$x=?$$x;A%$xu0$$x<=$#xx-&$x=<$$x?)$#xF3$$x?&%#xC%$#xF/$#xx)&$xD1%$x?'$$x>7$#xu,$$x=8&#xt-/&x<9$$x:;''x9<$$x,($#x7B$$x,M%%x-O$#xg:'$x.N$$x0L%%x/o%%x.p''x4j$$x5i))x5f))x5c$$x5b&&x8[&&x;A**x;7%%x;0$#xI)$$x;)$#xD'$$x;*$#xE&$$x;+$#xD'$$x;*$$x;'$#x@%$$x;*%%x;'&",
    -720, "tSxa0&&x]:&&xY=%%xY0$#xh/$$xY.$#xj.$$xV/%#xk0%%xV-$#xl/%$xR.$$xR)$#xk0$$xR(%#xl/$$xY%$#xl,$$xR-&#xl+&&xR.$#xk,&$xR/$$xR0%$xj-$$xR3$#xe2$$xRD$$xV@&&xY0'",
    815, "#x6%$$x7$%%x6%**x5&))x4'%%x3(''x4'''x5&%%x6%''x7$$*x7$))x6%$$x5&%%x4'%%x3(%%x2)%%x2&$$x1'$$x0(%%x/)$$x.*$$x-+$$x-'&&x,%$$x+&$$x*'%%x+&%%x*'--x)(''x*'33x)(,,x*'$$x)(&&x*'%%x)(%%x)%''x*$$%x*$%%x)%$$x(&&&x)%$$x(&%%x''&&x(&%%x''''x&(%%x%)%%x&'((x&(''x''$$x(&%%x''%%x(&$$x''$$x(&$$x''%%x(&$$x)%$$x(&&&x()$$x)($$x*'$$x+&$$x,%$$x+&%%x,%$$x-$()x0$$&x2&$$x3%&&x4$')x6%%%x7$&(x7$&&x7'$$x8&$$x:$*.x>$%%x=%&&x>$$(x@%$$xA$%",
    -385, "tzx-$$$x,+$$x)/))x*.''x+-''x,,%%x,/%%x-.$$x//$$x1-$$x3+$$x5)$$x6($$x7'%%x8&**x7'&&x6(&&x6%%%x5&%%x2)$$x1*$$x1$$$x/%$$x,(%",
    -392, "spx/'$#x4$$$x.*&&x-+%%x,,%%x+-%%x*.$$x)/$$x'1&&x(0$$x)/&&x*.'",
    387, "szv7&$$v6($$v5*%%v3-$$v20$$v21$$v22$$v23$$v37$$v3:$$v3;$$v5:%%v8*$#vC,$$v;&$#vD+$",
    -401, "t8x?)&&x>+$$x;*$#xC($$x;)$#xE&$$x;'$#xF%$$xF)&&xG($$xH'&&xF)$$xE*$$x?0$$x>*$$x<,$$x;-$",
    382, "UwF'$$wE)$$w?0$$w>1$$w>2%%w?0$$w?,$$w@'%%wA&$",
    1316, "wgv[($$vX,$$vW-$$vW.$$vW1$$vW2$$vX1$$vX2$$ve%$",
    388, "t5w6'$$w6($$w6)$$w6*$$w6+$$w7+$$w7,%%w6.$$w7-$$w8,$$w9*$",
    386, "riv+'$$v*)$$v)+$$v),$$v(-$$v(,$$v)'%%v()$$v'*&&v(($$v)&$",
    387, "ssv6%$$v6&$$v6'$$v5(%%v6&$",
    17, "r/vl%$$vj'$$vi($$vi'$",
    1156, "viv#&$$u~($$v#&$",
    1701, "w#u`&$",
    384, "rRvN$$$vM%$" }
fm.waters[1446] = { zone = 440, cols = 1002, rows = 668, wide = 6900, tall = 4600, -- Tanaris
    -2317, "#xAr|$$xBr{$$xCrz$$xDry$$xFrw$$xGrv$$xHru%%xJrs**xKrr**xLrq%%xMrp%%xNro%%xOrn%%xPrm$$xQrl%%xRrk$$xSrj&&xTri))xUrh''xVrg$$xXre$$xYrd$$xZrc((x[rb((xZrc..x[rb((x[sT''xXsW$$xosA((xys711x}s3$$x~s2,,y's-11y&s.$$x~s266xys7mmy's-''y+s)((y0s$--y5r{((yMrc''yNrb$$ypr@rqrqykrEDDxfsJ$$xesK;;xasONNxesKJ(rP4$$rP5$$rP8$$rP?$$rPD$$rPF$$rPG$$rPJ$$rPK$$rPN$$rPO$$rPP$$rPS$$rPX$$rP[$$rP]$$rP^$$rP_$$rPb$$rPf$#s>,$$rPr-$$rPr,++rPr3$$rPr4$$rPr5$$rPr6%%rPr9$#xerXO$rPr:$$rPr;&&rPr>$$rPr?$$rPr@&%sd$$$rPrF$$rPrG$$rPrH$$rPrI$$rPrN((rPr]$$rPr^55rPr]$$rPrX6(xVrg''xCrz--rPrS-#x>s#i(ug7((rPrN(#uc@''ubA$$rPrI'#t07'#u^N,'rPrE$#t,?$#tg,$$rPrD'#t+@'#tf-''rPrI(#t'I(#t]N(#u;r'((rPts((rPtx;;rPt}.",
    -987, "vLx0S%%x1R''x0S%%x.U$$x-V$$x*Y$$x)Z$$x([&&x)Z$$x([$$x']%%x&b$$x$d$$w{i$$wzj$$wyk$$wxl&&wwm$$wvn$$wuo$$wtp&&wsq%%wrr#$$wqr$%%wpr%$$wor&%%wnr'$$wlr)$$wjr+$$wir,$$sL%%#whr-%%sL&&#wgr.$$wfr/$$wer0$$sL'%#wfr/$$whr-'$sL)$&wir,'%sV%$%t)&$#wi$$#wmr($$t)'$#wlr)$$s[$%#t%-$#wm$$#wpr%%$s|%$#t$/$$s}3$#wor&%$s}4$$sa$%#s|6$#wqr$$$sz8$#wq%$#wtp&$sa&$#s{8$$sz<$$svB$#wuo%$svC$$sj%$#suD$#wsq%$so$$#suH$$so%$#sr%$#suJ$#wuo'$soQ%%soR$$s}E$#wxl)$s~E$$s~G$$s~H*$v'$$$v$*$#wu%$$u{%$#u~,$#v0%$#wuo$$uz1%#v/&$#wsq%$v-)$#v4'$$uz>%#wrr#$$s~I$#wpr%%$s~J$#uz=$$s~L$#tM%$#ux=$#wqr$&$s~Q$#uw>$$s~S'#tb%$#tr)$#uw?$$ta'$#tk$$#tp+$#u9$$#uuA$#v?&$#wpr%$$t_+$#tj'$#to,$#t|%$#u8&%#utB$#v?-$#vJ%$#wor&%$t_,$#ti3$#t|&$#ut@%#v>1$$s~T$#t^D$#u$($#u9%$#u>%$#v<2$#wlr)$$s}U$#t]K$#u9+$#usA$#v;3$#wkr*$$syZ$#tZM$#u8,$#urY$#vM%$#wjr+%$syr<$#u7-$#ur]%$syr9$#u6,$#uO%$#wkr*&$syr:'#u1$$#u5-$#uO*$#uq_%$u/'$#u4/$#uG&$#uN,$$u.5%#uF)$#uM.$#ue,$#up_$#wlj%$uF5$#udk%$syr9&#u-4$#uE7$#wkk%$u+7$#uB:$#uco$$u+R$#uaq$#wkW$$syrp$#u_r#$#wnT&$syse$$syrk$#uYr)$#wf%$$syrj%#uYr(%#wf'$#wmU$$wg[$$syrk$#uYr'$#wc`'$sysd&&stsi%#wb[$$wa]$$stsk&#vU$$#w^`%$vT%$$vS&$#w`^%$sts#(#u{Z$$u{Y$#w^`%$u{[$$u{^$#wb[$$u{]$#wcZ$$sos$'#v$T$#wb[%$v$S$$v$T&#wZ'$#wa]$$vX$$#wXe&$sos#$#vW&$$sjE'#tDrI'#v-K%#vW+$$vV,$#wYd'$v-T&#wT%$$wT&$$sfE$#tHA$#tpm(#va$$#wP*$$seE'#tH@'#v-W$#wPm%$v-]$$v-^$#wQl%$v-]$#wI$$$sj<(#tM2(#u,2(#v2W%#wH&%#wPm'$wC&$$v2V&#wC+$$vl$$#wD+$$vk&$#wFr(%$v7Q$#vj&$$v7Y$#wEr)$$v7[%#wDr*$$wAr-$$v7Z$#w@r.$$v<T$#wAr-$$v<S$#wBr,$$v<R$#wCr+&$v<Q$#w:$$$v<R$#vm'$#w9*$$v<Z*#w:r4$$w9r5$$w3&$#w8r6$$w3r;$$w4r:$$w6r8$$w+%$#w7r7'$v<[$#w+&$$v<_$#w,&$#w1%$$v<^$#w-*$$v<]$#w.r@&$v<[$#vz%$$v<^$#vy&$#w'%$$v<d$#w'&$#w-rA$$v<e$#w(rF$$v<f%#w*rD&$w%%$$v<j$$v<s2$$vAs-.",
    -1940, "u)y&&$#y4$$$y&*$#y3%$$y'*$#y/)$$y&2$$y$4$$y$9$$y&7$$y'6$$x|=%%x{C&%xu%&$xr$$#x|B%$xq%$$xq($#x|G$$xp*$#x{H$$xoT$$xkX$$xk]$$xl[$$xi_&&xid$$x[%$#xd%$#xjc%$xZ)$#xc&$$xY/$#xid$$xYr$$$xYr)$$xXr*%%xT%$#xWr+$$xTr.$$xQ$$#xSrL$$xPrO%%xQrN%%xMrR%%xOrP$$xD%$#xQrN%$xA)$$xA.$#xM$$#xPrJ$$xArY$$xBrX%%x>$$#xCrW$$x>%$#xBrX$$x>r]%%x=r^%%x>r]$$x?r[$$x>r]$$x;r`%%x<r_%%x;r`%%x9rb$$x6re$$x5rf&&x43$#xHrR$$x33&#xIrQ$$xJrP(%x34$$x26$$x28$#xH$$$x2ri%%x2V$$x2U$$x1V$$x6Q%%x7P%%x/%$#x8O$$x-(&#x9N&%x3&$$x-,$#x8O$$x-Z$$x/X$$x-Z$$x,[&&x-Z%%x.Y$$x,[$$x*^&&x)Z$$x*Y%%x+X%%x,W&&x+X%%x,W$$x-V%%x,W%%x+X$$x*Y&&x+X%%x,W$$x.U$$x/T$",
    -1336, "sgy'1''y&2$$x~N''x}P$$xyr'((xtr,''xor1**xpr0$$xqr/''xsr-$$xtr,%%xt)$#y#p$$xv&%#y$o$$y#p$$xw%$#x}r#$$xw$$#x|r$$$x}r#$$x~q''x~$$#y'l&&y(k''y(&$#y1b'$y)$$&y0c$$y/,$#y9Y$$y.,$#y:X%$y/$$#y1($$y2&$#y9Y%$y3$$$y:X''yAQ$$yB&$#yFL$$yB%$#yGK&&yFL$$yEM%%yGK$$yII$$yJH$$yKG%%yJH%%yF%$#yLF&$yG%$$yG&$$yHJ&$y@%$$yA%$$yA&$#yGK$$yBP$$yCO$$yDN$$yBP%%y<%$#yDN'$y<&$$y=%$$y=&$$y=U$$y<V$$y9$$#y;W$$y8Z$$y9Y$$y:X$$y9Y&&y4$$#y:X&$y3'$$y4'$$y3`''y4_%%y5^%%y4_((y5^((y:X((y?S((yDN''yHJ((yME((yR@(",
    -988, "r&xW:%%xV;&&xUF$$xTG&&xUF%%xTG$$xPK$$xOL((xNM$$xVI$$xVJ''xZF$$x[E''x[J((xaE,,xaD$$xa@,,xe<((xo2((xo-;;xf6$$xe7''xa;,,x`<$$xXC$$xYB$$xZA$$x[@''x]?$$x_=$$x`<%%x_=$$x]?&&xXC%%xYB$$xZA$$xo-22xo7''xo;((xkD$$xjE''x`O$$x_P$$x^Q$$x]R%%x[J$$xWN&&xXL$$xYG%%xZF$$x[E$$xZE$$xZA$$xX%$#x[@$$xXC$$xYB$$xZA$$xV@%%xTB$$xUA$$xV;$$xU<$$xT=$$xU<$$xV9$#xn$$$xU9$$xV%$#x]1%%x[2$$x[)$#xc*$$x_%$#xd)$$xd%$",
    -977, "r9xL-$$xK.'%xD%$$xD&$$xD($#xJ3$$xC;%%xD:%%xF'$#xK3$$xL2%%xM1%%xL7$$xK8$$xL7$$xM6$$xL7%%xL($#xR1&$xM&$%xR$$#xU.%%xT/$$xV-$$xU.&&xV-$$xT/$$xW,$$xX/%%xW0%%xX/$$xW:%%xX9%%xY8$$xZ7$$x[6''xZ7$$xY8$$xX9&&xW:((xX9$$xY8&&xX9$$xW:$$xT=%%xU<$$xU3$$xT3%%xV1%%xY*$$xX+%%x[($$xZ)$$x[(%%xY*%%xY)$",
    -986, "sDxZ7$$x[6$$x]5%%x^4$$x_3$$xb0$$xc/%%xe-$$xf,$$xe-$$xZ%$#x_%$#xc/$$xZ7((x[6$$x]5%%x^4$$x]5$$x[6$$x]%$#xc+$$xc*%%xb+$$x`-$",
    -440, "vWrP$$$rP&$$rP)$$rP*%%rP,$$rP-$$rP/$$rP0$$rP1%%rP2$$rP3$",
    979, "s;uM&$$uG-$$uG&$#uK)$$uG%$#uL&$",
    978, "cto%$$tn'$$to'$$tp'$$tq'$$tr%$",
    983, "u-ua%$$u`&%",
    1939, "s_uF%&" }
