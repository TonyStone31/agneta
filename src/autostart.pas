unit autostart;

{$mode ObjFPC}{$H+}

// Starting with the desktop, for this user only: an entry in the autostart
// folder on Linux, a value in the Run key on Windows, a launch agent on a Mac.

// Run from a USB stick, it means: start when that stick goes in, and at login
// when it is in already. Linux watches the folder that sticks appear in and a
// Mac starts a launch agent on each new disk; both look for the program at
// the same place on any stick, so the second stick starts it too. Windows has
// no such start (see below).

interface

const
  TrayOption = '--tray';   // start without showing the window
  AddOption = '--add';     // the files after it go into the vault

function StartsWithDesktop: boolean;
procedure SetStartsWithDesktop(Value: boolean);
// False on Windows run from a stick.
function CanStartWithDesktop: boolean;
// Linux: whether the desktop mounts a stick that goes in. Settings names the
// desktop's own setting when it cannot be told or changed from here.
function SticksMount(out Settings: string): boolean;
// Turns that on, for the desktops whose setting is known.
function LetSticksMount: boolean;

implementation

uses
  Classes, SysUtils, Process, ProgramHome{$IFNDEF DARWIN}, FAFormats{$ENDIF}{$IFDEF WINDOWS}, Registry{$ENDIF};

// Where the program is on its stick, from the top of the stick.
function PlaceOnStick: string;
begin
  Result := Copy(ProgramFile, Length(StickRoot) + 1, MaxInt);
end;

// Runs a system tool and tells whether it went well.
function RunTool(const Tool: string; const Args: array of string): boolean;
var
  P: TProcess;
  A: string;
begin
  P := TProcess.Create(nil);
  try
    P.Executable := Tool;
    for A in Args do
      P.Parameters.Add(A);
    P.Options := [poWaitOnExit, poNoConsole];
    P.ShowWindow := swoHIDE;
    try
      P.Execute;
      Result := P.ExitStatus = 0;
    except
      Result := False;
    end;
  finally
    P.Free;
  end;
end;

{$IFDEF UNIX}
// For the shell: the text in single quotes.
function ShellText(const S: string): string;
begin
  Result := '''' + StringReplace(S, '''', '''\''''', [rfReplaceAll]) + '''';
end;

// The script that starts the program from whichever stick has it.
function StickScript(const Folder, Place, Run: string): string;
begin
  Result := '#!/bin/sh' + LineEnding +
    '# Starts Agneta from its USB stick, when one is in. The folder of a stick' + LineEnding +
    '# shows up a moment before the stick is in it.' + LineEnding +
    'for i in 1 2 3 4 5 6 7 8 9 10; do' + LineEnding +
    '  for f in ' + ShellText(Folder) + '/*/' + ShellText(Place) + '; do' + LineEnding +
    '    if [ -f "$f" ]; then exec ' + Run + ' --tray; fi' + LineEnding +
    '  done' + LineEnding +
    '  sleep 1' + LineEnding +
    'done' + LineEnding +
    'exit 0' + LineEnding;
end;
{$ENDIF}

procedure SaveText(const FileName, Text: string);
var
  L: TStringList;
begin
  ForceDirectories(ExtractFilePath(FileName));
  L := TStringList.Create;
  try
    L.Text := Text;
    L.SaveToFile(FileName);
  finally
    L.Free;
  end;
end;

procedure DropFile(const FileName: string);
begin
  if FileExists(FileName) and not DeleteFile(FileName) then
    raise Exception.Create('Cannot delete ' + FileName);
end;

{$IF DEFINED(WINDOWS)}
const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';

function PlainStarts: boolean;
var
  R: TRegistry;
begin
  R := TRegistry.Create;
  try
    Result := R.OpenKeyReadOnly(RunKey) and R.ValueExists('Agneta');
  finally
    R.Free;
  end;
end;

procedure SetPlainStart(Value: boolean);
var
  R: TRegistry;
begin
  R := TRegistry.Create;
  try
    if not R.OpenKey(RunKey, True) then
      raise Exception.Create('The list of startup programs cannot be opened.');
    if Value then
      R.WriteString('Agneta', FileAssWindowsArgument(ParamStr(0)) + ' ' + TrayOption)
    else if R.ValueExists('Agneta') then
      R.DeleteValue('Agneta');
  finally
    R.Free;
  end;
end;

// Windows takes a program that starts itself from a stick for a USB worm:
// Defender removes it. There the stick has no start of its own.
function StickStarts: boolean;
begin
  Result := False;
end;

procedure SetStickStart(Value: boolean);
begin
end;

{$ELSEIF DEFINED(DARWIN)}

function EntryFile: string;
begin
  Result := GetUserDir + 'Library/LaunchAgents/agneta.autostart.plist';
end;

function StickEntryFile: string;
begin
  Result := GetUserDir + 'Library/LaunchAgents/agneta.stick.plist';
end;

function StickScriptFile: string;
begin
  Result := GetUserDir + 'Library/Application Support/Agneta/start-from-stick.sh';
end;

function XMLText(const S: string): string;
begin
  Result := StringReplace(StringReplace(S, '&', '&amp;', [rfReplaceAll]), '<', '&lt;', [rfReplaceAll]);
end;

function Agent(const Name: string; const Args: array of string; OnMount: boolean): string;
var
  A: string;
begin
  Result := '<?xml version="1.0" encoding="UTF-8"?>' + LineEnding +
    '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' + LineEnding +
    '<plist version="1.0"><dict>' + LineEnding +
    '<key>Label</key><string>' + Name + '</string>' + LineEnding +
    '<key>ProgramArguments</key><array>' + LineEnding;
  for A in Args do
    Result := Result + '<string>' + XMLText(A) + '</string>' + LineEnding;
  Result := Result + '</array>' + LineEnding + '<key>RunAtLoad</key><true/>' + LineEnding;
  if OnMount then
    Result := Result + '<key>StartOnMount</key><true/>' + LineEnding;
  Result := Result + '</dict></plist>' + LineEnding;
end;

function PlainStarts: boolean;
begin
  Result := FileExists(EntryFile);
end;

procedure SetPlainStart(Value: boolean);
begin
  if Value then
    SaveText(EntryFile, Agent('agneta.autostart', [ParamStr(0), TrayOption], False))
  else
    DropFile(EntryFile);
end;

function StickStarts: boolean;
begin
  Result := FileExists(StickEntryFile);
end;

procedure SetStickStart(Value: boolean);
begin
  if not Value then
  begin
    RunTool('/bin/launchctl', ['unload', StickEntryFile]);
    DropFile(StickEntryFile);
    DropFile(StickScriptFile);
    Exit;
  end;
  SaveText(StickScriptFile, StickScript(ExcludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(StickRoot))), PlaceOnStick, '"$f"'));
  SaveText(StickEntryFile, Agent('agneta.stick', ['/bin/sh', StickScriptFile], True));
  RunTool('/bin/launchctl', ['unload', StickEntryFile]);
  if not RunTool('/bin/launchctl', ['load', StickEntryFile]) then
    raise Exception.Create('The Mac did not take the agent that starts Agneta when the stick goes in.');
end;

{$ELSE}

function EntryFile: string;
begin
  Result := ExtractFilePath(ExcludeTrailingPathDelimiter(GetAppConfigDir(False))) + 'autostart/agneta.desktop';
end;

function ConfigHome: string;
begin
  Result := ExtractFilePath(ExcludeTrailingPathDelimiter(GetAppConfigDir(False)));
end;

function StickScriptFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) + 'start-from-stick.sh';
end;

function StickEntryFile: string;
begin
  Result := ConfigHome + 'autostart/agneta-stick.desktop';
end;

function UnitFile(const Kind: string): string;
begin
  Result := ConfigHome + 'systemd/user/agneta-stick.' + Kind;
end;

function PlainStarts: boolean;
begin
  Result := FileExists(EntryFile);
end;

function DesktopEntry(const Exec: string): string;
begin
  Result := '[Desktop Entry]' + LineEnding + 'Type=Application' + LineEnding + 'Name=Agneta' + LineEnding + 'Comment=Password manager' +
    LineEnding + 'Exec=' + Exec + LineEnding + 'Terminal=false' + LineEnding;
end;

procedure SetPlainStart(Value: boolean);
begin
  if Value then
    SaveText(EntryFile, DesktopEntry(FileAssDesktopArgument(ParamStr(0)) + ' ' + TrayOption) + 'Icon=' + ExtractFilePath(ParamStr(0)) + 'images/agneta-128.png' + LineEnding)
  else
    DropFile(EntryFile);
end;

function StickStarts: boolean;
begin
  Result := FileExists(StickScriptFile) and FileExists(UnitFile('path'));
end;

// At login the autostart entry runs the script; while logged in, systemd runs
// it each time the folder of the sticks changes.
procedure SetStickStart(Value: boolean);
var
  Folder: string;
begin
  if not Value then
  begin
    RunTool('systemctl', ['--user', 'disable', '--now', 'agneta-stick.path']);
    DropFile(UnitFile('path'));
    DropFile(UnitFile('service'));
    DropFile(StickEntryFile);
    DropFile(StickScriptFile);
    RunTool('systemctl', ['--user', 'daemon-reload']);
    Exit;
  end;
  Folder := ExcludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(StickRoot)));
  SaveText(StickScriptFile, StickScript(Folder, PlaceOnStick, '"$f"'));
  SaveText(StickEntryFile, DesktopEntry('/bin/sh ' + FileAssDesktopArgument(StickScriptFile)));
  SaveText(UnitFile('path'), '[Unit]' + LineEnding + 'Description=Start Agneta when its USB stick goes in' + LineEnding + LineEnding +
    '[Path]' + LineEnding + 'PathChanged=' + Folder + LineEnding + LineEnding + '[Install]' + LineEnding + 'WantedBy=default.target' + LineEnding);
  SaveText(UnitFile('service'), '[Unit]' + LineEnding + 'Description=Agneta from its USB stick' + LineEnding + LineEnding + '[Service]' +
    LineEnding + 'Type=simple' + LineEnding + 'KillMode=process' + LineEnding + 'ExecStart=/bin/sh ' + StickScriptFile + LineEnding);
  RunTool('systemctl', ['--user', 'daemon-reload']);
  if not RunTool('systemctl', ['--user', 'enable', '--now', 'agneta-stick.path']) then
    raise Exception.Create('systemd did not take the rule that starts Agneta when the stick goes in.');
end;

// The schema of the desktop's own setting for mounting sticks.
function MountSchema: string;
var
  Desk: string;
begin
  Desk := UpperCase(GetEnvironmentVariable('XDG_CURRENT_DESKTOP'));
  if Pos('CINNAMON', Desk) > 0 then
    Result := 'org.cinnamon.desktop.media-handling'
  else if Pos('MATE', Desk) > 0 then
    Result := 'org.mate.media-handling'
  else if (Pos('GNOME', Desk) > 0) or (Pos('UNITY', Desk) > 0) or (Pos('BUDGIE', Desk) > 0) then
    Result := 'org.gnome.desktop.media-handling'
  else
    Result := '';
end;

function SticksMount(out Settings: string): boolean;
var
  Answer: string;
begin
  Settings := '';
  Result := True;
  if MountSchema = '' then
  begin
    Settings := 'Agneta starts once the desktop has opened the stick. If it does not open sticks by itself, ' +
      'look in its settings for removable drives or media, "mount automatically".';
    Exit;
  end;
  if RunCommand('gsettings', ['get', MountSchema, 'automount'], Answer, [poNoConsole]) then
    Result := Trim(Answer) <> 'false';
end;

function LetSticksMount: boolean;
begin
  Result := (MountSchema <> '') and RunTool('gsettings', ['set', MountSchema, 'automount', 'true']);
end;

{$ENDIF}

{$IF DEFINED(WINDOWS) or DEFINED(DARWIN)}
function SticksMount(out Settings: string): boolean;
begin
  Settings := '';
  Result := True;
end;

function LetSticksMount: boolean;
begin
  Result := True;
end;
{$ENDIF}

function CanStartWithDesktop: boolean;
begin
  Result := {$IFDEF WINDOWS}not RunsFromStick{$ELSE}True{$ENDIF};
end;

function StartsWithDesktop: boolean;
begin
  if RunsFromStick then
    Result := StickStarts
  else
    Result := PlainStarts;
end;

// One way to start at a time: with the stick in, the copy on the disk stays
// out of the way.
procedure SetStartsWithDesktop(Value: boolean);
begin
  if RunsFromStick then
  begin
    SetStickStart(Value);
    if Value and PlainStarts then
      SetPlainStart(False);
  end
  else
    SetPlainStart(Value);
end;

end.
