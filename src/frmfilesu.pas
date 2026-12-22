unit frmfilesu;

{$mode ObjFPC}{$H+}

// The files of one entry in a big window: the list on the left, the chosen
// file on the right. Pictures, Markdown and text Agneta shows itself; every
// file can be saved, or opened with the program the system has for it.

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, ExtCtrls, StdCtrls, Grids, LCLType, InkPage, VaultStore;

type
  TFileData = function(Index: integer): TBytes of object;
  TFileAction = procedure(Index: integer) of object;

  { TfrmFiles }

  TfrmFiles = class(TForm)
    btnDelete: TButton;
    btnOpen: TButton;
    btnSave: TButton;
    grdFiles: TDrawGrid;
    imgPicture: TImage;
    lblCannot: TLabel;
    lblName: TLabel;
    memText: TMemo;
    pbHead: TPaintBox;
    pgMarkdown: TInkPage;
    pnlTools: TPanel;
    pnlView: TPanel;
    splFiles: TSplitter;
    procedure btnDeleteClick(Sender: TObject);
    procedure btnOpenClick(Sender: TObject);
    procedure btnSaveClick(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure FormCreate(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure grdFilesDrawCell(Sender: TObject; aCol, aRow: integer; aRect: TRect; aState: TGridDrawState);
    procedure grdFilesSelection(Sender: TObject; aCol, aRow: integer);
    procedure pbHeadPaint(Sender: TObject);
    procedure pgMarkdownLinkClick(Sender: TObject; const URL: string);
    procedure pgMarkdownResource(Sender: TObject; const URL: string; Destination: TStream; var Handled: boolean);
  private
    FFiles: array of TAttachment;
    FEntryName: string;
    FData: TFileData;
    FSave, FOpen, FDelete: TFileAction;
    FShown: integer;
    FLoad: TTimer;
    FFirstPlaced: boolean;
    procedure LoadChosen(Sender: TObject);
    procedure grdFilesWheel(Sender: TObject; Shift: TShiftState; WheelDelta: integer; MousePos: TPoint; var Handled: boolean);
    procedure ShowFile(Index: integer);
    procedure ClearView;
    procedure ShowOnly(Control: TControl);
    procedure PlaceWindow;
    procedure KeepSize;
    function KindOf(Index: integer): string;
  public
    // Start is the file to show first.
    procedure ShowFiles(const EntryName: string; const Files: array of TAttachment; Start: integer; Data: TFileData; Save, Open, Delete: TFileAction);
    // When the entry closes or the vault locks: nothing of the files stays on the screen.
    procedure Drop;
  end;

function IsMarkdownName(const Name: string): boolean;
// Null for what is no text, or too long to read here.
function TextOf(const Name: string; const Data: TBytes; out Text: string): boolean;
function PictureOf(const Data: TBytes; Picture: TPicture): boolean;

implementation

uses
  Math, StrUtils, LazUTF8, LCLIntf, URIParser, InkWebP, ListStyle, InkMarkdown, ProgramHome, WindowPlace;

  {$R *.lfm}

const
  MostText = 1024 * 1024;
  NotText: array[0..4] of string = ('.pdf', '.svg', '.html', '.htm', '.rtf');
  PictureNames: array[0..9] of string = ('.png', '.jpg', '.jpeg', '.gif', '.bmp', '.tif', '.tiff', '.webp', '.ico', '.xpm');

  // what the page asks for to show the chosen file itself
  ShownPicture = 'agneta-shown-file';

function Extension(const Name: string): string;
begin
  Result := LowerCase(ExtractFileExt(Name));
end;

// A GIF, or a WebP with more than one picture in it: the page plays those.
function IsAnimation(const Data: TBytes): boolean;
var
  Head: string;
begin
  SetLength(Head, Min(64, Length(Data)));
  if Head <> '' then
    Move(Data[0], Head[1], Length(Head));
  Result := (Copy(Head, 1, 4) = 'GIF8') or ((Copy(Head, 1, 4) = 'RIFF') and (Copy(Head, 9, 4) = 'WEBP') and (Pos('ANIM', Head) > 0));
end;

function IsMarkdownName(const Name: string): boolean;
begin
  Result := (Extension(Name) = '.md') or (Extension(Name) = '.markdown');
end;

function TextOf(const Name: string; const Data: TBytes; out Text: string): boolean;
var
  I: integer;
  B: byte;
begin
  Result := False;
  Text := '';
  if (Length(Data) > MostText) or (AnsiIndexText(Extension(Name), NotText) >= 0) or (AnsiIndexText(Extension(Name), PictureNames) >= 0) then
    Exit;
  for I := 0 to High(Data) do
  begin
    B := Data[I];
    // control characters other than line ends and tabs: something else
    if (B < 32) and not (B in [9, 10, 12, 13]) then
      Exit;
  end;
  SetLength(Text, Length(Data));
  if Length(Data) > 0 then
    Move(Data[0], Text[1], Length(Data));
  if FindInvalidUTF8Codepoint(PChar(Text), Length(Text)) >= 0 then
  begin
    FillChar(Text[1], Length(Text), 0);
    Text := '';
    Exit;
  end;
  // a byte order mark is no part of the text
  if Copy(Text, 1, 3) = #$EF#$BB#$BF then
    Delete(Text, 1, 3);
  Result := True;
end;

function PictureOf(const Data: TBytes; Picture: TPicture): boolean;
var
  Stream: TBytesStream;
  Header: rawbytestring;
  WebP: TInkWebP;
begin
  Result := False;
  if Length(Data) = 0 then
    Exit;
  Stream := TBytesStream.Create(Data);
  try
    try
      Header := '';
      SetLength(Header, Min(12, Length(Data)));
      Move(Data[0], Header[1], Length(Header));
      if InkIsWebP(Header) then
      begin
        WebP := TInkWebP.Create(Stream);
        try
          if WebP.Decoded then
          begin
            Picture.Assign(WebP.Bitmap);
            Result := True;
          end;
        finally
          WebP.Free;
        end;
      end
      else
      begin
        Picture.LoadFromStream(Stream);
        Result := (Picture.Graphic <> nil) and (Picture.Width > 0);
      end;
    except
      Picture.Clear;
      Result := False;
    end;
  finally
    Stream.Free;
  end;
end;

{ TfrmFiles }

procedure TfrmFiles.ShowFiles(const EntryName: string; const Files: array of TAttachment; Start: integer; Data: TFileData; Save, Open, Delete: TFileAction);
var
  I: integer;
  Area: TRect;
begin
  FEntryName := EntryName;
  SetLength(FFiles, Length(Files));
  for I := 0 to High(Files) do
    FFiles[I] := Files[I];
  FData := Data;
  FSave := Save;
  FOpen := Open;
  FDelete := Delete;
  FLoad.Enabled := False;
  Caption := 'Files of ' + EntryName;
  if not Visible then
    PlaceWindow;
  grdFiles.DefaultRowHeight := Scale96ToForm(52);
  grdFiles.RowCount := Length(FFiles);
  // one file needs no list beside it
  grdFiles.Visible := Length(FFiles) > 1;
  splFiles.Visible := grdFiles.Visible;
  splFiles.Left := grdFiles.Left + grdFiles.Width;
  FShown := -1;
  Show;
  BringToFront;
  pbHead.Invalidate;
  if Length(FFiles) = 0 then
  begin
    ClearView;
    Exit;
  end;
  Start := EnsureRange(Start, 0, High(FFiles));
  if grdFiles.Row <> Start then
    grdFiles.Row := Start;
  FLoad.Enabled := False;
  ShowFile(Start);
  if grdFiles.Visible then
    ActiveControl := grdFiles
  else
    ActiveControl := btnSave;
end;

// About twice as wide as Agneta's window, the first time; after that the size
// it was given last, on this computer. It opens over Agneta's window.
procedure TfrmFiles.PlaceWindow;
var
  Main: TCustomForm;
  Area: TRect;
begin
  Main := Application.MainForm;
  if not FFirstPlaced then
  begin
    FFirstPlaced := True;
    Width := Main.Width * 22 div 10;
    Height := Main.Height * 11 div 10;
    if FileExists(ComputerFile) then
      RestorePlace(Self, ComputerFile, 'Files');
  end;
  Area := Screen.MonitorFromWindow(Main.Handle).WorkareaRect;
  Width := Min(Width, Area.Width - Scale96ToForm(20));
  Height := Min(Height, Area.Height - Scale96ToForm(60));
  Left := EnsureRange(Main.Left + (Main.Width - Width) div 2, Area.Left, Max(Area.Left, Area.Right - Width));
  Top := EnsureRange(Main.Top + (Main.Height - Height) div 2, Area.Top, Max(Area.Top, Area.Bottom - Height - Scale96ToForm(36)));
end;

procedure TfrmFiles.KeepSize;
begin
  if Visible then
    SavePlace(Self, ComputerFile, 'Files');
end;

procedure TfrmFiles.Drop;
begin
  KeepSize;
  ClearView;
  FFiles := nil;
  FData := nil;
  FSave := nil;
  FOpen := nil;
  FDelete := nil;
  FLoad.Enabled := False;
  grdFiles.RowCount := 0;
  Hide;
end;

function TfrmFiles.KindOf(Index: integer): string;
var
  E: string;
begin
  E := Extension(FFiles[Index].Name);
  if AnsiIndexText(E, PictureNames) >= 0 then
    Result := 'Picture'
  else if IsMarkdownName(FFiles[Index].Name) then
    Result := 'Markdown'
  else if E = '.pdf' then
    Result := 'PDF'
  else if E = '.txt' then
    Result := 'Text'
  else if E <> '' then
    Result := UpperCase(Copy(E, 2, MaxInt)) + ' file'
  else
    Result := 'File';
end;

procedure TfrmFiles.ShowOnly(Control: TControl);
begin
  imgPicture.Visible := Control = imgPicture;
  pgMarkdown.Visible := Control = pgMarkdown;
  memText.Visible := Control = memText;
  lblCannot.Visible := Control = lblCannot;
end;

procedure TfrmFiles.ClearView;
begin
  imgPicture.Picture.Clear;
  pgMarkdown.LoadHTML('');
  memText.Clear;
  lblName.Caption := '';
  lblCannot.Caption := '';
  btnSave.Enabled := False;
  btnOpen.Enabled := False;
  btnDelete.Enabled := False;
  ShowOnly(lblCannot);
  FShown := -1;
end;

procedure TfrmFiles.ShowFile(Index: integer);
var
  Data: TBytes;
  Content: string;
begin
  if (Index < 0) or (Index > High(FFiles)) or (Index = FShown) then
    Exit;
  ClearView;
  FShown := Index;
  lblName.Caption := FFiles[Index].Name;
  btnSave.Enabled := True;
  btnOpen.Enabled := True;
  btnDelete.Enabled := True;
  Data := nil;
  try
    try
      Data := FData(Index);
    except
      on E: Exception do
      begin
        lblCannot.Caption := E.Message;
        btnSave.Enabled := False;
        btnOpen.Enabled := False;
        Exit;
      end;
    end;
    if IsAnimation(Data) then
    begin
      // the page plays it; the file comes again through pgMarkdownResource
      pgMarkdown.ImageFit := iifShrink;
      pgMarkdown.LoadHTML('<div align="center"><img src="' + ShownPicture + '"></div>');
      ShowOnly(pgMarkdown);
    end
    else if PictureOf(Data, imgPicture.Picture) then
      ShowOnly(imgPicture)
    else if TextOf(FFiles[Index].Name, Data, Content) then
    begin
      if IsMarkdownName(FFiles[Index].Name) then
      begin
        pgMarkdown.LoadMarkdown(Content);
        ShowOnly(pgMarkdown);
      end
      else
      begin
        memText.Text := Content;
        memText.SelStart := 0;
        ShowOnly(memText);
      end;
      if Content <> '' then
        FillChar(Content[1], Length(Content), 0);
    end
    else
      lblCannot.Caption := 'Agneta cannot show this kind of file yet.' + LineEnding + 'Save it, or open it with the program your system has for it.';
  finally
    if Data <> nil then
      FillChar(Data[0], Length(Data), 0);
  end;
end;

// Run through with the keys, only the file it stops at is read.
procedure TfrmFiles.grdFilesSelection(Sender: TObject; aCol, aRow: integer);
begin
  FLoad.Enabled := False;
  FLoad.Enabled := True;
end;

procedure TfrmFiles.LoadChosen(Sender: TObject);
begin
  FLoad.Enabled := False;
  if Visible then
    ShowFile(grdFiles.Row);
end;

// The wheel moves the list, not the choice.
procedure TfrmFiles.grdFilesWheel(Sender: TObject; Shift: TShiftState; WheelDelta: integer; MousePos: TPoint; var Handled: boolean);
begin
  grdFiles.TopRow := EnsureRange(grdFiles.TopRow - Sign(WheelDelta) * 3, grdFiles.FixedRows, Max(grdFiles.FixedRows, grdFiles.RowCount - grdFiles.VisibleRowCount));
  Handled := True;
end;

procedure TfrmFiles.grdFilesDrawCell(Sender: TObject; aCol, aRow: integer; aRect: TRect; aState: TGridDrawState);
var
  Size: string;
begin
  if aRow > High(FFiles) then
    Exit;
  grdFiles.Canvas.Brush.Color := RowColor(aRow, gdSelected in aState, False);
  grdFiles.Canvas.FillRect(aRect);
  if FFiles[aRow].Size >= 1024 * 1024 then
    Size := Format('%.1f MB', [FFiles[aRow].Size / (1024 * 1024)])
  else
    Size := Format('%.0n KB', [Max(1, FFiles[aRow].Size / 1024)]);
  // no picture at the start of the row: the text begins near the edge
  aRect.Left := aRect.Left - Scale96ToForm(RowTextLeft) + Scale96ToForm(14);
  DrawRowText(grdFiles, aRect, aRect.Right - Scale96ToForm(6), FFiles[aRow].Name, KindOf(aRow) + ' · ' + Size, False);
end;

procedure TfrmFiles.pbHeadPaint(Sender: TObject);
begin
  DrawHead(pbHead.Canvas, pbHead.ClientRect, FEntryName, IfThen(Length(FFiles) = 1, '1 file', Format('%d files', [Length(FFiles)])));
end;

procedure TfrmFiles.btnSaveClick(Sender: TObject);
begin
  if (FShown >= 0) and Assigned(FSave) then
    FSave(FShown);
end;

procedure TfrmFiles.btnDeleteClick(Sender: TObject);
begin
  if (FShown >= 0) and Assigned(FDelete) then
    FDelete(FShown);
end;

procedure TfrmFiles.btnOpenClick(Sender: TObject);
begin
  if (FShown >= 0) and Assigned(FOpen) then
    FOpen(FShown);
end;

procedure TfrmFiles.FormClose(Sender: TObject; var CloseAction: TCloseAction);
begin
  KeepSize;
  ClearView;
  CloseAction := caHide;
end;

procedure TfrmFiles.FormCreate(Sender: TObject);
begin
  memText.Font.Name := InkMonoFace;
  FLoad := TTimer.Create(Self);
  FLoad.Enabled := False;
  FLoad.Interval := 150;
  FLoad.OnTimer := @LoadChosen;
  grdFiles.OnMouseWheel := @grdFilesWheel;
end;

procedure TfrmFiles.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    Close;
    Key := 0;
  end
  else if (Key = VK_S) and (ssCtrl in Shift) then
  begin
    btnSaveClick(nil);
    Key := 0;
  end
  else if (Key = VK_DELETE) and (Shift = []) and not memText.Focused then
  begin
    btnDeleteClick(nil);
    Key := 0;
  end;
end;

// Web links go to the browser; a click is the person's own choice.
procedure TfrmFiles.pgMarkdownLinkClick(Sender: TObject; const URL: string);
var
  L: string;
begin
  L := LowerCase(URL);
  if (Pos('https://', L) = 1) or (Pos('http://', L) = 1) or (Pos('mailto:', L) = 1) then
    OpenURL(URL);
end;

// A picture in a Markdown file comes only from the files of the same entry,
// never from the disk or the network.
procedure TfrmFiles.pgMarkdownResource(Sender: TObject; const URL: string; Destination: TStream; var Handled: boolean);
var
  FileName, Path: string;
  I: integer;
  Data: TBytes;
begin
  Handled := True;
  if (URL = ShownPicture) and (FShown >= 0) then
  begin
    try
      Data := FData(FShown);
    except
      Exit;
    end;
    if Data <> nil then
    begin
      Destination.WriteBuffer(Data[0], Length(Data));
      FillChar(Data[0], Length(Data), 0);
    end;
    Exit;
  end;
  FileName := URL;
  if Pos('file:', LowerCase(FileName)) = 1 then
    if URIToFilename(URL, Path) then
      FileName := Path;
  FileName := ExtractFileName(StringReplace(FileName, '\', '/', [rfReplaceAll]));
  for I := 0 to High(FFiles) do
    if SameText(FFiles[I].Name, FileName) and (I <> FShown) then
    begin
      try
        Data := FData(I);
      except
        Exit;
      end;
      if Data <> nil then
      begin
        Destination.WriteBuffer(Data[0], Length(Data));
        FillChar(Data[0], Length(Data), 0);
      end;
      Exit;
    end;
end;

end.
