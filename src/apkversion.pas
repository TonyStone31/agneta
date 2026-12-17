unit ApkVersion;

{$mode ObjFPC}{$H+}

// The version of an Android app in an .apk file.

interface

// Such as 0.5, or '' when it cannot be told.
function VersionOfApp(const FileName: string): string;
// The same text, or '' when it is no version.
function CleanVersion(const Version: string): string;
// Number by number: 0.10 is newer than 0.9.
function IsNewer(const Version, Than: string): boolean;

implementation

uses
  Classes, SysUtils, StrUtils, Zipper;

type

  { TVersionText }

  TVersionText = class(TStringStream)
  private
    procedure TakeStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
    procedure KeepStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
  end;

procedure TVersionText.TakeStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
begin
  AStream := Self;
end;

// Without this it would be freed.
procedure TVersionText.KeepStream(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
begin
  AStream := nil;
end;

function VersionOfApp(const FileName: string): string;
var
  Zip: TUnZipper;
  Found: TVersionText;
  Names: TStringList;
begin
  Result := '';
  if not FileExists(FileName) then
    Exit;
  Zip := TUnZipper.Create;
  Found := TVersionText.Create('');
  Names := TStringList.Create;
  try
    try
      Names.Add('assets/version');   // build.gradle.kts reads it too
      Zip.FileName := FileName;
      Zip.OnCreateStream := @Found.TakeStream;
      Zip.OnDoneStream := @Found.KeepStream;
      Zip.UnZipFiles(Names);
      Result := Trim(Found.DataString);
    except
      on Exception do Result := '';   // half a file, or none of this kind
    end;
  finally
    Names.Free;
    Found.Free;
    Zip.Free;
  end;
  Result := CleanVersion(Result);
end;

function CleanVersion(const Version: string): string;
var
  C: char;
begin
  if Length(Version) > 20 then
    Exit('');
  for C in Version do
    if not (C in ['0'..'9', 'a'..'z', 'A'..'Z', '.', '-', '_']) then
      Exit('');
  Result := Version;
end;

function IsNewer(const Version, Than: string): boolean;
begin
  Result := (Version <> '') and ((Than = '') or (NaturalCompareText(Version, Than) > 0));
end;

end.
