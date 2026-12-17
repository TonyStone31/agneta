unit Hardening;

{$mode ObjFPC}{$H+}

// Keeps the memory of this program, with the open vault in it, out of crash
// dumps and away from other programs of the same user. In use from the start.

interface

implementation

{$IFDEF LINUX}
uses
  BaseUnix;

const
  PR_SET_DUMPABLE = 4;

function prctl(Option: longint; A, B, C, D: culong): longint; cdecl; external 'c';

var
  None: TRLimit;

initialization
  None.rlim_cur := 0;
  None.rlim_max := 0;
  fpSetRLimit(RLIMIT_CORE, @None);
  prctl(PR_SET_DUMPABLE, 0, 0, 0, 0);
{$ENDIF}

end.
