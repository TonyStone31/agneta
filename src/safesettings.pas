unit SafeSettings;

{$mode ObjFPC}{$H+}

// The settings file, written so that a stick pulled out at the wrong moment
// leaves the old file or the new one, never an empty or half one. A file that
// cannot be read is set aside, and the defaults are used.

// A unit that lists this one after XMLPropStorage gets this TXMLPropStorage in
// its forms in place of the LCL's.

interface

uses
  Classes, SysUtils, XMLPropStorage;

type

  { TXMLPropStorage }

  TXMLPropStorage = class(XMLPropStorage.TXMLPropStorage)
  private
    FDepth: integer;
    FWriting: boolean;
    function DraftName: string;
  protected
    function GetXMLFileName: string; override;
  public
    procedure StorageNeeded(ReadOnly: boolean); override;
    procedure FreeStorage; override;
  end;

// When FileName is there but empty or no XML that can be read, it gets
// another name beside it, and the answer is True.
function SetAsideIfBroken(const FileName: string): boolean;

implementation

uses
  Laz2_DOM, Laz2_XMLRead, VaultCrypt;

function SetAsideIfBroken(const FileName: string): boolean;
var
  Doc: TXMLDocument;
  Sound: boolean;
begin
  Result := False;
  if (FileName = '') or not FileExists(FileName) then
    Exit;
  Doc := nil;
  try
    ReadXMLFile(Doc, FileName);
    Sound := (Doc <> nil) and (Doc.DocumentElement <> nil);
  except
    Sound := False;
  end;
  Doc.Free;
  if Sound then
    Exit;
  Result := RenameFile(FileName, FileName + '.broken-' + FormatDateTime('yyyymmdd-hhnnss', Now));
end;

function CopyBytes(const Source, Target: string): boolean;
var
  Data: TBytes;
  F: TFileStream;
begin
  Data := ReadFileBytes(Source);
  F := TFileStream.Create(Target, fmCreate);
  try
    if Length(Data) > 0 then
      F.WriteBuffer(Data[0], Length(Data));
  finally
    F.Free;
  end;
  Result := True;
end;

{ TXMLPropStorage }

function TXMLPropStorage.DraftName: string;
begin
  Result := FileName + '.new';
end;

function TXMLPropStorage.GetXMLFileName: string;
begin
  if FWriting then
    Result := DraftName
  else
    Result := inherited GetXMLFileName;
end;

procedure TXMLPropStorage.StorageNeeded(ReadOnly: boolean);
begin
  if (FDepth = 0) and (FileName <> '') then
  begin
    SetAsideIfBroken(FileName);
    // what is written goes to a draft first, which starts as the file itself
    FWriting := not ReadOnly;
    if FWriting then
    try
      SysUtils.DeleteFile(DraftName);
      if FileExists(FileName) then
        CopyBytes(FileName, DraftName);
    except
      // the folder may be gone with the stick; nothing is written then
    end;
  end;
  Inc(FDepth);
  inherited StorageNeeded(ReadOnly);
end;

procedure TXMLPropStorage.FreeStorage;
var
  Wrote: boolean;
begin
  // the last one out writes the draft
  inherited FreeStorage;
  Dec(FDepth);
  if (FDepth > 0) or not FWriting then
    Exit;
  FWriting := False;
  Wrote := False;
  try
    if FileExists(DraftName) then
    begin
      WriteFileSafely(FileName, ReadFileBytes(DraftName));
      Wrote := True;
    end;
  except
    // settings not written are no reason to stop
  end;
  if Wrote or FileExists(DraftName) then
    SysUtils.DeleteFile(DraftName);
end;

end.
