unit siteicon;

{$mode ObjFPC}{$H+}
{$modeswitch AdvancedRecords}

// Gets the icon a site shows in a browser tab. Only the site itself is asked,
// or the address it names for the icon; a service that knows all icons would
// learn which sites are in the vault.

// The pictures come from strangers. Only PNG and ICO are read, after a look at
// their size, and what is kept is a new small PNG.

interface

uses
  Classes, SysUtils, ChangePage;

const
  IconSize = 48;

type
  ENoAnswer = class(Exception);

  // Icon is nil when the site has none that can be read. Without an answer
  // nothing is known about it.
  TIconFoundEvent = procedure(const Host: string; const Icon: TBytes; Answered: boolean; Left: integer) of object;

  { TIconThread }

  TIconThread = class(TSiteThread)
  private
    FIcon: TBytes;
    FAnswered: boolean;
    FOnFound: TIconFoundEvent;
  protected
    procedure AskSite; override;
    procedure Report; override;
  public
    constructor Create(const Hosts: TStringArray; AOnFound: TIconFoundEvent);
  end;

// The icons a page names, the best first.
function IconLinks(const HTML, BaseURL: string): TStringArray;

// Makes a PNG of at most IconSize pixels a side. Nil when it is no picture that
// can be read.
function MakeIcon(const Data: TBytes): TBytes;

// Raises ENoAnswer when the site cannot be reached.
function FindIcon(const Host: string; Reader: TWebReader): TBytes;

implementation

uses
  Math, StrUtils, SAX, FPImage, FPCanvas, FPImgCanv, FPReadPNG, FPWritePNG;

const
  MaxSide = 1024;
  MaxTries = 4;
  PngStart: array[0..7] of byte = ($89, $50, $4E, $47, $0D, $0A, $1A, $0A);

type
  TIconLink = record
    URL: string;
    Score: integer;
  end;

  { TIconLinkReader }

  TIconLinkReader = class
  private
    FBase: string;
    FLinks: array of TIconLink;
    procedure StartTag(Sender: TObject; const NamespaceURI, LocalName, QName: SAXString; Atts: TSAXAttributes);
  end;

  // Bytes whose end is checked at each read.

  { TSafeBytes }

  TSafeBytes = record
    Data: TBytes;
    function At(Index: int64): byte;
    function word(Index: int64): integer;    // little endian
    function Long(Index: int64): int64;
  end;

function TSafeBytes.At(Index: int64): byte;
begin
  if (Index < 0) or (Index > High(Data)) then
    raise EFormatError.Create('The picture ends too early.');
  Result := Data[Index];
end;

function TSafeBytes.word(Index: int64): integer;
begin
  Result := At(Index) or (At(Index + 1) shl 8);
end;

function TSafeBytes.Long(Index: int64): int64;
begin
  Result := word(Index) or (int64(word(Index + 2)) shl 16);
end;

{ TIconLinkReader }

procedure TIconLinkReader.StartTag(Sender: TObject; const NamespaceURI, LocalName, QName: SAXString; Atts: TSAXAttributes);
var
  Rel, URL: string;
  Link: TIconLink;
  Side, I: integer;
begin
  if LocalName = 'base' then
  begin
    URL := AbsoluteURL(FBase, Attribute(Atts, 'href'));
    if URL <> '' then
      FBase := URL;
  end;
  if LocalName <> 'link' then
    Exit;
  Rel := ' ' + LowerCase(Attribute(Atts, 'rel')) + ' ';
  if (Pos(' icon ', Rel) = 0) and (Pos(' apple-touch-icon', Rel) = 0) then
    Exit;
  Link.URL := AbsoluteURL(FBase, Attribute(Atts, 'href'));
  if (Link.URL = '') or EndsText('.svg', Link.URL) or ContainsText(Attribute(Atts, 'type'), 'svg') then
    Exit;
  // "32x32"; the one for a phone's home screen is a PNG of 180 when nothing is said
  Side := StrToIntDef(ExtractWord(1, LowerCase(Attribute(Atts, 'sizes')), ['x', ' ']), IfThen(Pos(' icon ', Rel) > 0, 24, 180));
  // big enough comes first, and of those the smallest
  if Side >= IconSize then
    Link.Score := 2000 - Min(Side, 1900)
  else
    Link.Score := Max(Side, 0);
  I := 0;
  while (I <= High(FLinks)) and (FLinks[I].Score >= Link.Score) do
    Inc(I);
  Insert(Link, FLinks, I);
end;

function IconLinks(const HTML, BaseURL: string): TStringArray;
var
  Found: TIconLinkReader;
  I: integer;
begin
  Result := nil;
  Found := TIconLinkReader.Create;
  try
    Found.FBase := BaseURL;
    ReadTags(HTML, @Found.StartTag);
    SetLength(Result, Length(Found.FLinks));
    for I := 0 to High(Result) do
      Result[I] := Found.FLinks[I].URL;
  finally
    Found.Free;
  end;
end;

function IsPng(const Data: TBytes): boolean;
begin
  Result := (Length(Data) > 33) and CompareMem(@Data[0], @PngStart, SizeOf(PngStart));
end;

// Only the parts that make the picture. A color profile or a text can be huge
// once it is unpacked, and would be kept with the icon.
function PictureParts(const Bytes: TSafeBytes): TBytes;
const
  Parts: array[0..4] of string = ('IHDR', 'PLTE', 'tRNS', 'IDAT', 'IEND');
var
  P, Size: int64;
  Name: string;
  I: integer;
begin
  Result := Copy(Bytes.Data, 0, SizeOf(PngStart));
  P := SizeOf(PngStart);
  repeat
    Size := 0;
    Name := '';
    for I := 0 to 3 do
    begin
      Size := Size shl 8 + Bytes.At(P + I);
      Name := Name + char(Bytes.At(P + 4 + I));
    end;
    // with its size, name and checksum
    Inc(Size, 12);
    Bytes.At(P + Size - 1);
    if AnsiMatchStr(Name, Parts) then
      Insert(Copy(Bytes.Data, P, Size), Result, Length(Result));
    Inc(P, Size);
  until Name = 'IEND';
end;

function ReadPng(const Data: TBytes): TFPMemoryImage;
var
  Bytes: TSafeBytes;
  Reader: TFPReaderPNG;
  Input: TBytesStream;

  function Side(Index: integer): integer;
  begin
    if (Bytes.word(Index) <> 0) then
      Exit(MaxInt);
    Result := Bytes.At(Index + 2) shl 8 + Bytes.At(Index + 3);
  end;

begin
  Bytes.Data := Data;
  if not InRange(Side(16), 1, MaxSide) or not InRange(Side(20), 1, MaxSide) then
    raise EFormatError.Create('The picture has a strange size.');
  Input := TBytesStream.Create(PictureParts(Bytes));
  Result := TFPMemoryImage.Create(0, 0);
  Reader := TFPReaderPNG.Create;
  try
    try
      Result.LoadFromStream(Input, Reader);
    except
      Result.Free;
      raise;
    end;
  finally
    Input.Free;
    Reader.Free;
  end;
end;

// The picture in an ICO file that starts at Start: a bitmap without its file
// header, upside down, with a mask of one bit behind it.
function ReadBitmap(const Bytes: TSafeBytes; Start: int64): TFPMemoryImage;
var
  Wide, High_, Depth, Colors, X, Y, Index: integer;
  Palette, Pixels, Mask, RowSize, MaskSize, P: int64;
  Color: TFPColor;
  HasAlpha: boolean;

  procedure Take(P: int64);
  begin
    Color.Blue := Bytes.At(P) * 257;
    Color.Green := Bytes.At(P + 1) * 257;
    Color.Red := Bytes.At(P + 2) * 257;
  end;

begin
  Wide := Bytes.Long(Start + 4);
  High_ := Bytes.Long(Start + 8) div 2;
  Depth := Bytes.word(Start + 14);
  if (Bytes.Long(Start) <> 40) or (Bytes.Long(Start + 16) <> 0) or not InRange(Wide, 1, 256) or not InRange(High_, 1, 256) or not (Depth in [1, 4, 8, 24, 32]) then
    raise EFormatError.Create('This kind of icon is not read.');
  Colors := 0;
  if Depth <= 8 then
  begin
    Colors := Bytes.Long(Start + 32);
    if not InRange(Colors, 1, 1 shl Depth) then
      Colors := 1 shl Depth;
  end;
  Palette := Start + 40;
  Pixels := Palette + Colors * 4;
  RowSize := (int64(Wide) * Depth + 31) div 32 * 4;
  Mask := Pixels + RowSize * High_;
  MaskSize := (Wide + 31) div 32 * 4;

  HasAlpha := False;
  if Depth = 32 then
    for P := 0 to int64(Wide) * High_ - 1 do
      if Bytes.At(Pixels + P * 4 + 3) <> 0 then
      begin
        HasAlpha := True;
        Break;
      end;

  Result := TFPMemoryImage.Create(Wide, High_);
  try
    for Y := 0 to High_ - 1 do
      for X := 0 to Wide - 1 do
      begin
        P := Pixels + RowSize * (High_ - 1 - Y);
        Color := colBlack;
        if Depth >= 24 then
          Take(P + int64(X) * Depth div 8)
        else
        begin
          Index := (Bytes.At(P + X * Depth div 8) shr (8 - Depth - X * Depth mod 8)) and (1 shl Depth - 1);
          if Index < Colors then
            Take(Palette + Index * 4);
        end;
        if HasAlpha then
          Color.Alpha := Bytes.At(P + X * 4 + 3) * 257
        else if Bytes.At(Mask + MaskSize * (High_ - 1 - Y) + X div 8) and ($80 shr (X mod 8)) <> 0 then
          Color.Alpha := 0;
        Result.Colors[X, Y] := Color;
      end;
  except
    Result.Free;
    raise;
  end;
end;

// The smallest one that is big enough, or else the biggest.
function ReadIco(const Data: TBytes): TFPMemoryImage;
var
  Bytes: TSafeBytes;
  I, Side, Score, BestScore: integer;
  Best, Size: int64;
begin
  Bytes.Data := Data;
  Best := -1;
  BestScore := -1;
  for I := 0 to Min(Bytes.word(4), 64) - 1 do
  begin
    Side := Bytes.At(6 + I * 16);
    if Side = 0 then
      Side := 256;
    if Side >= IconSize then
      Score := 1000 - Side
    else
      Score := Side;
    // of two the same size the one with more colors
    Score := Score * 64 + Min(Bytes.word(6 + I * 16 + 6), 63);
    if Score > BestScore then
    begin
      BestScore := Score;
      Best := 6 + I * 16;
    end;
  end;
  if Best < 0 then
    raise EFormatError.Create('The icon is empty.');
  Size := Bytes.Long(Best + 8);
  Best := Bytes.Long(Best + 12);
  if (Size < 40) or (Best + Size > Length(Data)) then
    raise EFormatError.Create('The icon ends too early.');
  if IsPng(Copy(Data, Best, Size)) then
    Result := ReadPng(Copy(Data, Best, Size))
  else
    Result := ReadBitmap(Bytes, Best);
end;

// Clear pixels do not count for the color, or an icon would get a dark edge.
function Smaller(Image: TFPMemoryImage): TFPMemoryImage;
var
  Scale: double;
  Canvas: TFPImageCanvas;
  Average: TFPBoxInterpolation;
begin
  Scale := Max(Image.Width, Image.Height) / IconSize;
  Result := TFPMemoryImage.Create(Max(1, Trunc(Image.Width / Scale)), Max(1, Trunc(Image.Height / Scale)));
  Canvas := TFPImageCanvas.Create(Result);
  Average := TFPBoxInterpolation.Create;
  try
    Canvas.Interpolation := Average;
    Canvas.StretchDraw(0, 0, Result.Width, Result.Height, Image);
  finally
    Canvas.Free;
    Average.Free;
  end;
end;

function MakeIcon(const Data: TBytes): TBytes;
var
  Image, Small: TFPMemoryImage;
  Writer: TFPWriterPNG;
  Output: TBytesStream;
begin
  Result := nil;
  Image := nil;
  try
    if IsPng(Data) then
      Image := ReadPng(Data)
    else if (Length(Data) > 22) and (Data[0] = 0) and (Data[1] = 0) and (Data[2] = 1) and (Data[3] = 0) then
      Image := ReadIco(Data);
  except
    on Exception do
      Exit;   // not a picture after all
  end;
  if Image = nil then
    Exit;
  Writer := TFPWriterPNG.Create;
  Output := TBytesStream.Create;
  try
    if Max(Image.Width, Image.Height) > IconSize then
    begin
      Small := Smaller(Image);
      Image.Free;
      Image := Small;
    end;
    Writer.UseAlpha := True;
    Writer.WordSized := False;
    Writer.Indexed := False;
    Image.SaveToStream(Output, Writer);
    Result := Copy(Output.Bytes, 0, Output.Size);
  finally
    Output.Free;
    Writer.Free;
    Image.Free;
  end;
end;

function FindIcon(const Host: string; Reader: TWebReader): TBytes;
var
  Page: TReply;
  Links: TStringArray;
  I: integer;
  Failed: boolean;
begin
  Result := nil;
  if not IsPublicName(Host) then
    Exit;
  Page := Reader.Read('https://' + Host + '/');
  // some sites only answer with the www
  if (Page.Status = 0) and not Reader.Stopped then
    Page := Reader.Read('https://www.' + Host + '/');
  if Page.Status = 0 then
    raise ENoAnswer.Create(Page.Problem);
  Links := IconLinks(Page.Body, Page.URL);
  SetLength(Links, Min(Length(Links), MaxTries - 1));
  Insert(AbsoluteURL(Page.URL, '/favicon.ico'), Links, Length(Links));
  Failed := False;
  for I := 0 to High(Links) do
  begin
    if Reader.Stopped then
      Exit;
    Page := Reader.Read(Links[I]);
    if Page.Status = 200 then
      Result := MakeIcon(BytesOf(Page.Body));
    if Result <> nil then
      Exit;
    Failed := Failed or (Page.Status = 0) or (Page.Status = 429) or (Page.Status >= 500);
  end;
  // it may have one after all
  if Failed then
    raise ENoAnswer.Create('The icon could not be fetched.');
end;

{ TIconThread }

constructor TIconThread.Create(const Hosts: TStringArray; AOnFound: TIconFoundEvent);
begin
  FOnFound := AOnFound;
  inherited Create(Hosts);
end;

procedure TIconThread.AskSite;
begin
  FIcon := nil;
  FAnswered := False;
  try
    FIcon := FindIcon(FSite, FReader);
    FAnswered := True;
  except
    on Exception do ;   // tried again another day
  end;
end;

procedure TIconThread.Report;
begin
  FOnFound(FSite, FIcon, FAnswered, FLeft);
end;

end.
