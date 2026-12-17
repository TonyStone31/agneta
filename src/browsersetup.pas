unit browsersetup;

{$mode ObjFPC}{$H+}

// Brave, Chrome and their relatives tell other programs about password boxes
// only when started with an option, Firefox only with a variable set or the
// desktop's accessibility turned on. This puts them into the user's own menu
// entries; the files of the system stay as they are.

interface

// The browsers a menu entry was found for, and whether all have the option.
function BrowsersFound(out AllSet: boolean): string;
procedure SetUpBrowsers;
procedure UndoBrowsers;
// A browser that runs now and was started without the option, or ''.
function BrowserWithoutOption: string;
// Ends those browsers as a log-out would, and starts them again with the
// option and the tabs they had. False when one does not end or is not known.
function RestartBrowsers: boolean;

implementation

uses
  Classes, SysUtils, StrUtils, FileUtil, LazFileUtils, System.IOUtils
  {$IFDEF LINUX}, BaseUnix, Unix, dbus, DBusAsk{$ENDIF};

const
  Option = '--force-renderer-accessibility=form-controls';
  OptionName = '--force-renderer-accessibility';
  Mark = 'X-Agneta-Copy=true';   // an entry copied from the system's
  // what Firefox reads at its start instead
  Variable = 'GNOME_ACCESSIBILITY=1';
  Names: array[0..7] of string = ('brave', 'google-chrome', 'chromium', 'microsoft-edge',
    'vivaldi', 'opera', 'thorium', 'firefox');
  // as people know them, for the messages
  Shown: array[0..7] of string = ('Brave', 'Chrome', 'Chromium', 'Edge',
    'Vivaldi', 'Opera', 'Thorium', 'Firefox');

function ShownName(const Name: string): string;
var
  I: integer;
begin
  for I := 0 to High(Names) do
    if Names[I] = Name then
      Exit(Shown[I]);
  Result := Name;
end;

function IsFirefox(const Name: string): boolean;
begin
  Result := StartsStr('firefox', Name);
end;

// Where the command of an Exec line starts, after an "env" with the variables
// it sets, as in the entries of Snap.
function CommandAt(const Line: string): integer;
var
  Next: integer;
  Part: string;
begin
  Result := 6;
  repeat
    while (Result <= Length(Line)) and (Line[Result] = ' ') do
      Inc(Result);
    Next := PosEx(' ', Line, Result);
    if Next = 0 then
      Next := Length(Line) + 1;
    Part := Copy(Line, Result, Next - Result);
    if (Part <> 'env') and ((Pos('=', Part) = 0) or StartsStr('"', Part)) then
      Exit;
    Result := Next;
  until Result > Length(Line);
end;

function UserDir: string;
begin
  Result := GetEnvironmentVariable('XDG_DATA_HOME');
  if Result = '' then
    Result := IncludeTrailingPathDelimiter(GetUserDir) + '.local/share';
  Result := IncludeTrailingPathDelimiter(Result) + 'applications/';
end;

// Shortcuts on the desktop are entries of the user's as well.
function DesktopDir: string;
begin
  Result := TPath.GetDesktopPath;
  if Result = '' then
    Result := GetUserDir + 'Desktop';
  Result := IncludeTrailingPathDelimiter(Result);
end;

// Which of the browsers the command of an Exec line starts, or ''.
function BrowserOf(const Line: string): string;
var
  Command, N: string;
begin
  Result := '';
  if not StartsStr('Exec=', Line) then
    Exit;
  Command := Copy(Line, CommandAt(Line), MaxInt);
  if StartsStr('"', Command) then
    Command := Copy2Symb(Copy(Command, 2, MaxInt), '"')
  else
    Command := Copy2Space(Command);
  Command := ExtractFileName(Command);
  for N in Names do
    if StartsStr(N, Command) then
      Exit(N);
end;

// The mark of the browser on this Exec line, not of the other kind.
function HasOption(const Line: string): boolean;
begin
  if IsFirefox(BrowserOf(Line)) then
    Result := Pos(Variable, Line) > 0
  else
    Result := Pos(OptionName, Line) > 0;
end;

function WithOption(const Line: string): string;
var
  I: integer;
begin
  I := CommandAt(Line);
  if IsFirefox(BrowserOf(Line)) then
  begin
    if I > 6 then
      Exit(Copy(Line, 1, I - 1) + Variable + ' ' + Copy(Line, I, MaxInt));
    Exit('Exec=env ' + Variable + ' ' + Copy(Line, 6, MaxInt));
  end;
  if Copy(Line, I, 1) = '"' then
    I := PosEx('"', Line, I + 1) + 1
  else
    while (I <= Length(Line)) and (Line[I] <> ' ') do
      Inc(I);
  Result := Copy(Line, 1, I - 1) + ' ' + Option + Copy(Line, I, MaxInt);
end;

// Adds the option to the lines that start a browser. True when one changed.
function AddTo(Lines: TStringList): boolean;
var
  I: integer;
begin
  Result := False;
  for I := 0 to Lines.Count - 1 do
    if (BrowserOf(Lines[I]) <> '') and not HasOption(Lines[I]) then
    begin
      Lines[I] := WithOption(Lines[I]);
      Result := True;
    end;
end;

function EntriesIn(const Dirs: string): TStringList;
begin
  Result := FindAllFiles(Dirs, '*.desktop', False);
end;

// Only a plain file of the user's own is changed: a link may lead to an entry
// of the system or of somebody else.
function OwnFile(const F: string): boolean;
{$IFDEF LINUX}
var
  Info: Stat;
begin
  Result := (fpLStat(F, Info) = 0) and fpS_ISREG(Info.st_mode) and (Info.st_uid = fpGetUID);
end;
  {$ELSE}
begin
  Result := True;
end;
{$ENDIF}

// The Exec line as it was before AddTo, or the line itself.
function WithoutOption(const Line: string): string;
var
  I: integer;
begin
  Result := Line;
  if not HasOption(Line) then
    Exit;
  if IsFirefox(BrowserOf(Line)) then
  begin
    // an env of its own, or the variable added to the env of a Snap entry
    if StartsStr('Exec=env ' + Variable + ' ', Line) then
      Exit('Exec=' + Copy(Line, Length('Exec=env ' + Variable + ' ') + 1, MaxInt));
    I := Pos(Variable + ' ', Line);
    if (I > 0) and (I < CommandAt(Line)) then
      Delete(Result, I, Length(Variable) + 1);
  end
  else
    Result := StringReplace(Line, ' ' + Option, '', []);
end;

// With a semicolon between them.
function SystemDirs: string;
var
  Dir: string;
begin
  Result := GetEnvironmentVariable('XDG_DATA_DIRS');
  if Result = '' then
    Result := '/usr/local/share:/usr/share';
  Dir := Result;
  Result := '';
  for Dir in Dir.Split([':'], TStringSplitOptions.ExcludeEmpty) do
    Result := Result + ';' + IncludeTrailingPathDelimiter(Dir) + 'applications/';
  Delete(Result, 1, 1);
end;

function BrowsersFound(out AllSet: boolean): string;
var
  Seen, Found, Files, Lines: TStringList;
  F, Line, N: string;
begin
  AllSet := True;
  Seen := TStringList.Create;
  Found := TStringList.Create;
  Lines := TStringList.Create;
  Files := EntriesIn(DesktopDir + ';' + UserDir + ';' + SystemDirs);
  try
    Found.Sorted := True;
    Found.Duplicates := dupIgnore;
    Found.StrictDelimiter := True;
    for F in Files do
    begin
      // a link of the user's is left as it is, so it does not count
      if (StartsStr(DesktopDir, F) or StartsStr(UserDir, F)) and not OwnFile(F) then
      begin
        Seen.Add(ExtractFileName(F));
        Continue;
      end;
      // the user's entry hides one of the same name in the system
      if not StartsStr(DesktopDir, F) then
      begin
        if Seen.IndexOf(ExtractFileName(F)) >= 0 then
          Continue;
        Seen.Add(ExtractFileName(F));
      end;
      Lines.LoadFromFile(F);
      for Line in Lines do
      begin
        N := BrowserOf(Line);
        if N = '' then
          Continue;
        Found.Add(ShownName(N));
        AllSet := AllSet and HasOption(Line);
      end;
    end;
    AllSet := AllSet and (Found.Count > 0);
    Result := StringReplace(Found.CommaText, ',', ', ', [rfReplaceAll]);
  finally
    Files.Free;
    Lines.Free;
    Found.Free;
    Seen.Free;
  end;
end;

procedure SetUpBrowsers;
var
  Files, Lines: TStringList;
  F, Mine: string;
  I: integer;
begin
  ForceDirectories(UserDir);
  Lines := TStringList.Create;
  // entries the user has already, web apps among them
  Files := EntriesIn(UserDir + ';' + DesktopDir);
  try
    for F in Files do
    begin
      if not OwnFile(F) then
        Continue;
      Lines.LoadFromFile(F);
      if AddTo(Lines) then
        Lines.SaveToFile(F);
    end;
    Files.Free;
    Files := EntriesIn(SystemDirs);
    for F in Files do
    begin
      Mine := UserDir + ExtractFileName(F);
      if FileExists(Mine) or FileIsSymlink(Mine) then
        Continue;
      Lines.LoadFromFile(F);
      I := Lines.IndexOf('[Desktop Entry]');
      if (I < 0) or not AddTo(Lines) then
        Continue;
      Lines.Insert(I + 1, Mark);
      Lines.SaveToFile(Mine);
    end;
  finally
    Files.Free;
    Lines.Free;
  end;
end;

procedure UndoBrowsers;
var
  Files, Lines: TStringList;
  F: string;
  I: integer;
  Changed: boolean;
begin
  Lines := TStringList.Create;
  Files := EntriesIn(UserDir + ';' + DesktopDir);
  try
    for F in Files do
    begin
      if not OwnFile(F) then
        Continue;
      Lines.LoadFromFile(F);
      if Lines.IndexOf(Mark) >= 0 then
      begin
        DeleteFile(F);
        Continue;
      end;
      // only the lines that start a browser, each as it was
      Changed := False;
      for I := 0 to Lines.Count - 1 do
        if (BrowserOf(Lines[I]) <> '') and (WithoutOption(Lines[I]) <> Lines[I]) then
        begin
          Lines[I] := WithoutOption(Lines[I]);
          Changed := True;
        end;
      if Changed then
        Lines.SaveToFile(F);
    end;
  finally
    Files.Free;
    Lines.Free;
  end;
end;

{$IFDEF LINUX}
// A file of a process, or '' when it is gone. These files do not know their size.
function ProcText(const ProcessID, Name: string): string;
var
  F: TFileStream;
  Buffer: array[0..65535] of char;
begin
  Result := '';
  try
    F := TFileStream.Create('/proc/' + ProcessID + '/' + Name, fmOpenRead or fmShareDenyNone);
    try
      SetString(Result, PChar(@Buffer), F.Read(Buffer, SizeOf(Buffer)));
    finally
      F.Free;
    end;
  except
    on Exception do ;
  end;
end;

// Only a browser somebody sits at counts: on this screen, with the usual
// profile. Others are started by programs, for tests and the like.
function IsOurs(const ProcessID, Line: string): boolean;
var
  S: string;
begin
  Result := (Pos('--headless', Line) = 0) and (Pos('--user-data-dir', Line) = 0) and (Pos(#0'-profile'#0, Line) = 0) and
    (Pos(#0'--profile'#0, Line) = 0);
  if not Result then
    Exit;
  for S in ProcText(ProcessID, 'environ').Split([#0]) do
    if StartsStr('DISPLAY=', S) then
      Exit(S = 'DISPLAY=' + GetEnvironmentVariable('DISPLAY'));
end;

// Whether the desktop has its accessibility turned on, for every program.
function DesktopAccessible: boolean;
var
  Session: PDBusConnection;
  Reply: PDBusMessage;
  Iter, Value: DBusMessageIter;
begin
  Result := False;
  Session := OpenBus(DBUS_BUS_SESSION);
  if Session = nil then
    Exit;
  Reply := AskBus(Session, 'org.a11y.Bus', '/org/a11y/bus', 'org.freedesktop.DBus.Properties', 'Get', ['org.a11y.Status', 'IsEnabled'], 2000);
  if Reply <> nil then
  begin
    if FirstValue(Reply, Iter) and Enter(@Iter, Value) and not IterFlag(@Value, Result) then
      Result := False;
    dbus_message_unref(Reply);
  end;
  CloseBus(Session);
end;

// Firefox has no option to show; it is in its environment or not needed.
function FirefoxSetUp(const ProcessID: string): boolean;
begin
  Result := (Pos(#0 + Variable + #0, #0 + ProcText(ProcessID, 'environ')) > 0) or DesktopAccessible;
end;

function FindWithoutOption(out ProcessID: TPid): string;
const
  Programs: array[0..10] of string = ('brave', 'chrome', 'chromium', 'chromium-browser', 'msedge', 'vivaldi-bin',
    'opera', 'thorium', 'firefox', 'firefox-bin', 'firefox-esr');
var
  R: TSearchRec;
  Line, Command: string;
begin
  Result := '';
  ProcessID := 0;
  if FindFirst('/proc/*', faDirectory, R) <> 0 then
    Exit;
  try
    repeat
      Line := '';
      if R.Name[1] in ['0'..'9'] then
        Line := ProcText(R.Name, 'cmdline');
      // the helpers of a browser have a type; the browser itself has none
      if (Line = '') or (Pos('--type=', Line) > 0) or (Pos('-contentproc', Line) > 0) or (Pos(OptionName, Line) > 0) then
        Continue;
      // these browsers write their command line anew, with spaces
      Command := ExtractFileName(ExtractWord(1, Line, [#0, ' ']));
      if AnsiMatchStr(Command, Programs) and IsOurs(R.Name, Line) and not (IsFirefox(Command) and FirefoxSetUp(R.Name)) then
      begin
        ProcessID := StrToInt(R.Name);
        Exit(Command);
      end;
    until FindNext(R) <> 0;
  finally
    FindClose(R);
  end;
end;

// The command of the menu entry that starts this browser itself, not one of
// its web apps.
function StartCommand(const ProcessName: string): string;
var
  Files, Lines: TStringList;
  F, Line: string;
begin
  Result := '';
  Files := EntriesIn(UserDir);
  Lines := TStringList.Create;
  try
    for F in Files do
    begin
      Lines.LoadFromFile(F);
      for Line in Lines do
        // google-chrome runs as chrome, microsoft-edge as msedge
        if (BrowserOf(Line) <> '') and HasOption(Line) and (Pos('--app-id', Line) = 0) and
          (Pos('--incognito', Line) = 0) and (Pos(Copy(StringReplace(ProcessName, 'ms', '', []), 1, 5), Line) > 0) then
        begin
          Result := Copy(Line, 6, MaxInt);
          // %U and the like stand for addresses to open
          if Pos(' %', Result) > 0 then
            SetLength(Result, Pos(' %', Result) - 1);
          Exit;
        end;
    end;
  finally
    Lines.Free;
    Files.Free;
  end;
end;

function BrowserWithoutOption: string;
var
  ProcessID: TPid;
begin
  Result := FindWithoutOption(ProcessID);
end;

function RestartBrowsers: boolean;
var
  ProcessID: TPid;
  Name, Command: string;
  Commands: TStringList;
  Start: QWord;
begin
  Result := True;
  Commands := TStringList.Create;
  try
    repeat
      Name := FindWithoutOption(ProcessID);
      if Name = '' then
        Break;
      Command := StartCommand(Name);
      if (Command = '') or (fpKill(ProcessID, SIGTERM) <> 0) then
        Exit(False);
      Start := GetTickCount64;
      while fpKill(ProcessID, 0) = 0 do
      begin
        if GetTickCount64 - Start > 15000 then
          Exit(False);
        Sleep(100);
      end;
      if Commands.IndexOf(Command) < 0 then
        Commands.Add(Command);
    until False;
    // The shell ends at once, so the browser is not a child of this program.
    // Firefox offers its tabs again by itself.
    for Command in Commands do
      if IsFirefox(BrowserOf('Exec=' + Command)) then
        fpSystem('cd && setsid ' + Command + ' >/dev/null 2>&1 &')
      else
        fpSystem('cd && setsid ' + Command + ' --restore-last-session >/dev/null 2>&1 &');
  finally
    Commands.Free;
  end;
end;
{$ELSE}

function BrowserWithoutOption: string;
begin
  Result := '';
end;

function RestartBrowsers: boolean;
begin
  Result := False;
end;
{$ENDIF}

end.
