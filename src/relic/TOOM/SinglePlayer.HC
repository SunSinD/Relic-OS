#exe {Cd(__DIR__);};;
#include "MainDrawer.HC";

// The game loop is TOP-LEVEL code, not wrapped in a function.
// ExeFile("SinglePlayer.HC") executes top-level statements directly, so
// the loop starts as soon as DOOM finishes compiling.  Wrapping this in
// `U0 TOOMStart()` would make ExeFile only DEFINE the function and never
// call it: DOOM would compile and immediately exit, leaving the desktop
// frozen on a blank screen.
WinBorder(OFF);
WinMax;
winmgr.show_menu=FALSE;
AutoComplete(OFF);
MsSet(GR_WIDTH/2,GR_HEIGHT/2);
gameExit=FALSE;
FlushMsgs;
U64 r;
CDC *title=GetGrLump("TITLEPIC");
TOOMChromeOff;
// Relic OS: RelicDoomBegin sets draw_it=&DrawDesktop (desktop heap).
// Do not set draw_it here: ExeFile heap draw_it can fail over DolDoc.
DocClear;
while(TRUE) {
  winmgr.show_menu=FALSE;
  if(gameExit)
    break;
  if(ms.pos.y<20)
    MsSet(ms.pos.x,GR_HEIGHT/2);
  // Hold the presenter while the title + menu are composed so the desktop
  // never shows a title screen with the menu half drawn.
  TOOMFrameBegin;
  TallBlot(doom_scrn,0,0,GR_HEIGHT,title);
  r=MainMenu;
  TOOMChromeOff;
  TOOMFrameEnd;
  Refresh;
  if(!r || gameExit) {
     gameExit=TRUE;
     DocClear;
     break;
  }
}
active_menu=NULL;
paused=FALSE;
in_level=FALSE;
TOOMStopTasks;
TOOMFrameEnd;
FlushMsgs;
DocClear;
