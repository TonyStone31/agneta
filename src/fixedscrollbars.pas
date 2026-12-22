unit FixedScrollBars;

{ On GTK3 the scroll bars of Cinnamon and GNOME float over the window and
  grow when the mouse is over them; the LCL then lays the window out again at
  every step, and the buttons shrink and flash.  This turns those floating
  bars off for Agneta, so a scroll bar keeps one width while it shows.  It must
  come before Interfaces in the program's uses. }

{$mode objfpc}{$H+}

interface

implementation

{$IFDEF LCLGTK3}
function setenv(Name, Value: PChar; Overwrite: longint): longint; cdecl; external 'c';

initialization
  setenv('GTK_OVERLAY_SCROLLING', '0', 1);
{$ENDIF}

end.
