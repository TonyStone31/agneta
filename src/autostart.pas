unit autostart;

{$mode ObjFPC}{$H+}

// Starting with the desktop, for this user only: an entry in the autostart
// folder on Linux, a value in the Run key on Windows, a launch agent on a Mac.

interface

const
  TrayOption = '--tray';   // start without showing the window

function StartsWithDesktop: boolean;
procedure SetStartsWithDesktop(Value: boolean);

implementation

uses
  Classes, SysUtils{$IFNDEF DARWIN}, FAFormats{$ENDIF}{$IFDEF WINDOWS}, Registry{$ENDIF};

{$IF DEFINED(WINDOWS)}
const
  RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run';

function StartsWithDesktop: boolean;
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

procedure SetStartsWithDesktop(Value: boolean);
var
  R: TRegistry;
begin
  R := TRegistry.Create;
  try
    if not R.OpenKey(RunKey, True) then
      raise Exception.Create('The list of startup programs cannot be opened.');
    if Value then
      R.WriteString('Agneta', FileAssWindowsArgument(ParamStr(0)) + ' ' + TrayOption)
    else
      R.DeleteValue('Agneta');
  finally
    R.Free;
  end;
end;

{$ELSEIF DEFINED(DARWIN)}

function EntryFile: string;
begin
  Result := GetUserDir + 'Library/LaunchAgents/agneta.autostart.plist';
end;

function StartsWithDesktop: boolean;
begin
  Result := FileExists(EntryFile);
end;

procedure SetStartsWithDesktop(Value: boolean);
var
  L: TStringList;
begin
  if not Value then
  begin
    if FileExists(EntryFile) and not DeleteFile(EntryFile) then
      raise Exception.Create('Cannot delete ' + EntryFile);
    Exit;
  end;
  ForceDirectories(ExtractFilePath(EntryFile));
  L := TStringList.Create;
  try
    L.Add('<?xml version="1.0" encoding="UTF-8"?>');
    L.Add('<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">');
    L.Add('<plist version="1.0"><dict>');
    L.Add('<key>Label</key><string>agneta.autostart</string>');
    L.Add('<key>ProgramArguments</key><array>');
    L.Add('<string>' + StringReplace(StringReplace(ParamStr(0), '&', '&amp;', [rfReplaceAll]), '<', '&lt;', [rfReplaceAll]) + '</string>');
    L.Add('<string>' + TrayOption + '</string>');
    L.Add('</array>');
    L.Add('<key>RunAtLoad</key><true/>');
    L.Add('</dict></plist>');
    L.SaveToFile(EntryFile);
  finally
    L.Free;
  end;
end;

{$ELSE}

function EntryFile: string;
begin
  Result := ExtractFilePath(ExcludeTrailingPathDelimiter(GetAppConfigDir(False))) + 'autostart/agneta.desktop';
end;

function StartsWithDesktop: boolean;
begin
  Result := FileExists(EntryFile);
end;

procedure SetStartsWithDesktop(Value: boolean);
var
  L: TStringList;
begin
  if not Value then
  begin
    if FileExists(EntryFile) and not DeleteFile(EntryFile) then
      raise Exception.Create('Cannot delete ' + EntryFile);
    Exit;
  end;
  ForceDirectories(ExtractFilePath(EntryFile));
  L := TStringList.Create;
  try
    L.Add('[Desktop Entry]');
    L.Add('Type=Application');
    L.Add('Name=Agneta');
    L.Add('Comment=Password manager');
    L.Add('Exec=' + FileAssDesktopArgument(ParamStr(0)) + ' ' + TrayOption);
    L.Add('Icon=' + ExtractFilePath(ParamStr(0)) + 'images/agneta-128.png');
    L.Add('Terminal=false');
    L.SaveToFile(EntryFile);
  finally
    L.Free;
  end;
end;
{$ENDIF}

end.
