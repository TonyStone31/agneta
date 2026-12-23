unit DiagLog;

{$mode ObjFPC}{$H+}

// What happened inside the program, for finding a fault: connections, calls,
// locking, updates. Plain text beside the vault, as it holds no secrets: no
// password, user name, site or entry ever goes in here. Any thread may write.
// A bug report may carry it, after the person has read it.

interface

// Where it goes; nothing is written before this is set.
procedure DiagStart(const FileName: string);

// One line, with the time in front.
procedure Diag(const Text: string);
procedure DiagFmt(const Text: string; const Args: array of const);

// Where the error being handled now came from. Its message stays out, as it may
// name an entry or a file.
procedure DiagError(E: TObject);

implementation

uses
  Classes, SysUtils, SyncObjs, Math;

const
  MostBytes = 1024 * 1024;   // then the older half goes to .old

var
  Lock: TCriticalSection;
  Target: string;

procedure DiagStart(const FileName: string);
begin
  Lock.Enter;
  try
    Target := FileName;
  finally
    Lock.Leave;
  end;
end;

procedure Diag(const Text: string);
var
  F: TFileStream;
  Line: string;
begin
  Line := FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now) + '  ' + Text + LineEnding;
  Lock.Enter;
  try
    if Target = '' then
      Exit;
    try
      if FileExists(Target) then
      begin
        F := TFileStream.Create(Target, fmOpenReadWrite or fmShareDenyWrite);
        if F.Size > MostBytes then
        begin
          F.Free;
          DeleteFile(Target + '.old');
          RenameFile(Target, Target + '.old');
          F := TFileStream.Create(Target, fmCreate);
        end;
      end
      else
        F := TFileStream.Create(Target, fmCreate);
      try
        F.Seek(0, soEnd);
        F.WriteBuffer(Line[1], Length(Line));
      finally
        F.Free;
      end;
    except
      // a full disk or a folder without the right: the program goes on
      on EStreamError do ;
      on EInOutError do ;
    end;
  finally
    Lock.Leave;
  end;
end;

procedure DiagFmt(const Text: string; const Args: array of const);
begin
  Diag(Format(Text, Args));
end;

procedure DiagError(E: TObject);
var
  Places: string;
  I: integer;
begin
  Places := HexStr(ExceptAddr);
  for I := 0 to Min(ExceptFrameCount, 12) - 1 do
    Places := Places + ' ' + HexStr(ExceptFrames[I]);
  DiagFmt('Error %s at %s.', [E.ClassName, Places]);
end;

initialization
  Lock := TCriticalSection.Create;

finalization
  // so that a program that went away can be told from one that was closed
  if ErrorAddr <> nil then
    DiagFmt('Ended by runtime error %d at %s.', [ExitCode, Trim(BackTraceStrFunc(ErrorAddr))])
  else
    Diag('Ended.');
  FreeAndNil(Lock);

end.
