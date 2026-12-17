unit applepages;

{$mode ObjFPC}{$H+}

// The pages where sites let you change your password, as far as Apple's
// password-manager-resources lists them. The list and its license are in the
// folder apple. To do without: take out the folder, this unit, its two
// resources in the project and the one call. The phone app reads the list
// as it is (android/app/build.gradle.kts, ChangePage.kt).

interface

// Host is like www.example.com. Empty when the list does not have it.
function ApplePage(const Host: string): string;

implementation

uses
  Classes, SysUtils, LCLType, StrUtils, fpjson, jsonparser;

var
  Pages: TJSONObject = nil;

procedure LoadPages;
var
  Stream: TResourceStream;
  Data: TJSONData;
begin
  Stream := TResourceStream.Create(HINSTANCE, 'APPLE_PAGES', RT_RCDATA);
  try
    Data := GetJSON(Stream);
  finally
    Stream.Free;
  end;
  if Data is TJSONObject then
    Pages := TJSONObject(Data)
  else
  begin
    Data.Free;
    Pages := TJSONObject.Create;
  end;
end;

function ApplePage(const Host: string): string;
var
  Name: string;
  Dot: integer;
begin
  Result := '';
  if Pages = nil then
    LoadPages;
  Name := LowerCase(Host);
  // login.example.com, then example.com, but never a lone com
  while (Result = '') and (Pos('.', Name) > 0) do
  begin
    Result := Pages.Get(Name, '');
    Dot := Pos('.', Name);
    Delete(Name, 1, Dot);
  end;
  if not StartsStr('https://', Result) then
    Result := '';
end;

finalization
  Pages.Free;
end.
