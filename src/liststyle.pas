unit liststyle;

{$mode objfpc}{$H+}

// The bands of the lists, so all of them look alike, and the icons.

interface

uses
  Classes, Graphics, Controls, Grids, VaultStore;

// Behind a row: one that is chosen, one under the mouse, or every other one.
function RowColor(Row: integer; Picked, Hot: boolean): TColor;
function HoverColor: TColor;
// The two lines of text of a row, and the line below it. Lit is for a title the
// mouse is on.
procedure DrawRowText(Grid: TDrawGrid; const R: TRect; Right: integer; const Title, Line2: string; Lit: boolean);
// Light text on a dark background.
function IsDark: boolean;

// The band on top of the windows at the browser, so they are known at once.
// The icon of a site, on a light plate where the theme is dark.
procedure DrawSitePicture(C: TCanvas; const Box: TRect; Picture: TGraphic);
procedure DrawHead(C: TCanvas; const R: TRect; const Title, Detail: string);

// For an entry without a picture.
function KindIcon(Kind: TEntryKind): integer;

// Fills the list, in the color of the theme's text.
procedure LoadIcons(Icons: TImageList);

const
  // where things are in a row, for drawing and for the mouse
  RowTextLeft = 56;
  RowIcon = 24;
  // room in front for a picture of the entry
  RowPictureLeft = 12;
  RowPicture = 32;

  // the numbers below and in the forms count from the top of this list
  IconNames: array[0..30] of string = (
    'add',
    'delete',
    'copy',
    'reveal',
    'hide',
    'login',
    'note',
    'attachment',
    'favorite',
    'favorite-filled',
    'generate',
    'open-website',
    'import',
    'lock',
    'back',
    'menu',
    'save',
    'trash-empty',
    'trash-full',
    'codes',
    'help',
    'scan',
    'about',
    'audit',
    'phone',
    'settings',
    'log',
    'update',
    'quit',
    'card',
    'person');
  icCopy = 2;
  icReveal = 3;
  icHide = 4;
  icLogin = 5;
  icNote = 6;
  icFavorite = 8;
  icFavoriteFilled = 9;
  icGenerate = 10;
  icOpenSite = 11;
  icLock = 13;
  icMenu = 15;
  icSave = 16;
  icTrashEmpty = 17;
  icTrashFull = 18;
  icCodes = 19;
  icHelp = 20;
  icScan = 21;
  icAbout = 22;
  icAudit = 23;
  icPhone = 24;
  icSettings = 25;
  icLog = 26;
  icUpdate = 27;
  icQuit = 28;
  icCard = 29;
  icPerson = 30;
  // behind a site's icon on a dark background
  PlateColor = TColor($E4E4E4);
  // of the wren
  Accent = TColor($5A48A0);

implementation

uses
  SysUtils, FPImage, IntfGraphics, InkDraw;

var
  Logo: TPortableNetworkGraphic;

procedure DrawSitePicture(C: TCanvas; const Box: TRect; Picture: TGraphic);
begin
  // many are made for a white page, some of them black on nothing
  if IsDark then
  begin
    C.Brush.Color := PlateColor;
    C.Pen.Color := PlateColor;
    C.RoundRect(Box, Box.Width div 4, Box.Width div 4);
  end;
  C.StretchDraw(Box, Picture);
end;

procedure DrawHead(C: TCanvas; const R: TRect; const Title, Detail: string);
var
  Size, Line, X, Y: integer;

  procedure Put(const S: string; AColor: TColor; AStyle: TFontStyles; AtY: integer);
  begin
    C.Font.Color := AColor;
    C.Font.Style := AStyle;
    C.TextRect(Rect(X, AtY, R.Right, AtY + Line + 2), X, AtY, S);
  end;

begin
  if Logo = nil then
  begin
    Logo := TPortableNetworkGraphic.Create;
    Logo.LoadFromResourceName(HINSTANCE, 'UI_APP');
  end;
  C.AntialiasingMode := amOn;
  C.Brush.Style := bsSolid;
  C.Brush.Color := Accent;
  C.FillRect(R);
  Size := R.Height * 2 div 3;
  X := R.Left + R.Height div 4;
  Y := R.Top + (R.Height - Size) div 2;
  C.Brush.Color := clWhite;
  C.Pen.Color := clWhite;
  C.Ellipse(X, Y, X + Size, Y + Size);
  C.StretchDraw(Bounds(X + Size div 8, Y + Size div 8, Size - Size div 4, Size - Size div 4), Logo);
  C.Brush.Style := bsClear;
  Line := C.TextHeight('Hg');
  X := R.Left + R.Height * 11 div 10;
  Y := (R.Top + R.Bottom) div 2;
  Put(Title, clWhite, [fsBold], Y - Line);
  Put(Detail, MixColor(Accent, clWhite, 0.85), [], Y);
end;

function IsDark: boolean;

  function Light(Color: TColor): integer;
  begin
    Color := ColorToRGB(Color);
    Result := Red(Color) + 2 * Green(Color) + Blue(Color);
  end;

begin
  Result := Light(clWindow) < Light(clWindowText);
end;

function HoverColor: TColor;
begin
  Result := MixColor(clWindow, clWindowText, 0.1);
end;

function RowColor(Row: integer; Picked, Hot: boolean): TColor;
begin
  if Picked then
    Result := MixColor(clWindow, clHighlight, 0.25)
  else if Hot then
    Result := HoverColor
  else if Odd(Row) then
    Result := MixColor(clWindow, clWindowText, 0.03)
  else
    Result := clWindow;
end;

procedure DrawRowText(Grid: TDrawGrid; const R: TRect; Right: integer; const Title, Line2: string; Lit: boolean);
var
  C: TCanvas;
  TextLeft, H: integer;
begin
  C := Grid.Canvas;
  TextLeft := R.Left + Grid.Scale96ToForm(RowTextLeft);
  C.Brush.Style := bsClear;
  C.Font.Assign(Grid.Font);
  C.Font.Color := clWindowText;
  C.Font.Style := [fsBold];
  if Lit then
    C.Font.Style := [fsBold, fsUnderline];
  H := C.TextHeight('Hg');
  C.TextRect(Rect(TextLeft, R.Top, Right, R.Bottom), TextLeft,
    (R.Top + R.Bottom) div 2 - H, Title);
  C.Font.Style := [];
  C.Font.Color := clGrayText;
  C.TextRect(Rect(TextLeft, R.Top, Right, R.Bottom), TextLeft,
    (R.Top + R.Bottom) div 2 + Grid.Scale96ToForm(1), Line2);
  C.Pen.Color := clBtnFace;
  C.Line(TextLeft, R.Bottom - 1, R.Right, R.Bottom - 1);
end;

function KindIcon(Kind: TEntryKind): integer;
const
  Icons: array[TEntryKind] of integer = (icLogin, icNote, icCard, icPerson);
begin
  Result := Icons[Kind];
end;

procedure LoadIcons(Icons: TImageList);
var
  IconName: string;
  Size: integer;
  Pictures: array[0..1] of TCustomBitmap;

  function Tinted(const Resource: string): TCustomBitmap;
  var
    Img: TLazIntfImage;
    X, Y: integer;
    Ink, P: TFPColor;
  begin
    Result := TPortableNetworkGraphic.Create;
    Result.LoadFromResourceName(HINSTANCE, Resource);
    Ink := TColorToFPColor(ColorToRGB(clWindowText));
    Img := Result.CreateIntfImage;
    try
      for Y := 0 to Img.Height - 1 do
        for X := 0 to Img.Width - 1 do
        begin
          P := Img.Colors[X, Y];
          P.Red := Ink.Red;
          P.Green := Ink.Green;
          P.Blue := Ink.Blue;
          Img.Colors[X, Y] := P;
        end;
      Result.LoadFromIntfImage(Img);
    finally
      Img.Free;
    end;
  end;

begin
  Icons.Clear;
  Icons.RegisterResolutions([24, 48]);
  for IconName in IconNames do
  begin
    for Size := 0 to 1 do
      Pictures[Size] := Tinted(UpperCase('UI_' + StringReplace(IconName, '-', '_', [rfReplaceAll]) + '_' + IntToStr(24 * (Size + 1))));
    Icons.AddMultipleResolutions([Pictures[0], Pictures[1]]);
    Pictures[0].Free;
    Pictures[1].Free;
  end;
end;

finalization
  Logo.Free;
end.
