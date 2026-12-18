unit frmphoneappu;

{$mode ObjFPC}{$H+}

// Brings the app, or a newer one, to the phone: a code for its camera, and a
// small web server that lives as long as this window.

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, InkLabel, fpqrcodegen, AppServer;

type

  { TfrmPhoneApp }

  TfrmPhoneApp = class(TForm)
    btnClose: TButton;
    lblFirst: TInkLabel;
    lblThen: TInkLabel;
    lblState: TLabel;
    pbCode: TPaintBox;
    pnlLow: TPanel;
    tmrLook: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure pbCodePaint(Sender: TObject);
    procedure tmrLookTimer(Sender: TObject);
  private
    FServer: TAppServer;
    FCode: TQRCodeGenerator;
  end;

// Where the app lies, beside the program. A released Agneta has it inside and
// puts it there.
function PhoneAppFile: string;

implementation

uses
  LCLType, ProgramHome;

  {$R *.lfm}

  {$IFDEF PHONE_APP}
{$R phoneapp.res}
  {$ENDIF}

var
  Unpacked: boolean;

function PhoneAppFile: string;
var
  Inside: TResourceStream;
  Beside: TBytesStream;
begin
  // beside the program, on the stick when it runs from one
  Result := ExtractFilePath(ProgramFile) + 'agneta.apk';
  if Unpacked or (FindResource(HINSTANCE, 'PHONE_APP', RT_RCDATA) = 0) then
    Exit;
  Inside := TResourceStream.Create(HINSTANCE, 'PHONE_APP', RT_RCDATA);
  Beside := TBytesStream.Create;
  try
    try
      if FileExists(Result) then
        Beside.LoadFromFile(Result);
      if (Beside.Size <> Inside.Size) or not CompareMem(Beside.Memory, Inside.Memory, Inside.Size) then
        Inside.SaveToFile(Result);
      Unpacked := True;
    except
      on EStreamError do ;   // no room or no right to write; the window says it is missing
    end;
  finally
    Beside.Free;
    Inside.Free;
  end;
end;

{ TfrmPhoneApp }

procedure TfrmPhoneApp.FormCreate(Sender: TObject);
const
  ByCable = 'copy agneta.apk from the folder of this program to the phone, for example with a cable, and tap it there.';
begin
  if FileExists(PhoneAppFile) then
    FServer := TAppServer.Create(PhoneAppFile);
  if (FServer <> nil) and (FServer.Address <> '') then
  begin
    FCode := TQRCodeGenerator.Create;
    FCode.ErrorCorrectionLevel := EccMEDIUM;
    FCode.Generate(FServer.Address);
    lblThen.Caption := 'Then open the file that was downloaded and tap <b>Update</b> or <b>Install</b>. A phone that is connected already stays connected.<br><br>' +
      '<b>Not in a public Wi-Fi:</b> the download is not encrypted. Turn on the hotspot of the phone there and connect this computer to it.<br><br>' +
      Format('If the address does not open, a firewall may be in the way: it has to let port %d (TCP) through. Or ', [FServer.Port]) + ByCable;
  end
  else
  begin
    if FServer = nil then
      lblFirst.Caption := '<b>The app is not here.</b> The file agneta.apk belongs in the folder of this program.'
    else
      lblFirst.Caption := '<b>There is no network</b>, so the phone cannot fetch the app.';
    lblThen.Visible := FServer <> nil;
    lblThen.Caption := 'Connect the computer to the same Wi-Fi as the phone and open this again, or ' + ByCable;
    pbCode.Visible := False;
  end;
end;

procedure TfrmPhoneApp.FormDestroy(Sender: TObject);
begin
  FServer.Free;
  FCode.Free;
end;

procedure TfrmPhoneApp.tmrLookTimer(Sender: TObject);
begin
  if (FServer <> nil) and FServer.Sent then
    lblState.Caption := 'The phone has the file now. Open it there.';
end;

procedure TfrmPhoneApp.pbCodePaint(Sender: TObject);
const
  Quiet = 4;   // light squares around the code, which cameras need
var
  X, Y, Side, Edge: integer;
begin
  if FCode = nil then
    Exit;
  Side := pbCode.Height div (FCode.Size + 2 * Quiet);
  Edge := Side * (FCode.Size + 2 * Quiet);
  // black on white in a dark theme too
  pbCode.Canvas.Brush.Color := clWhite;
  X := (pbCode.Width - Edge) div 2;
  pbCode.Canvas.FillRect(X, 0, X + Edge, Edge);
  pbCode.Canvas.Brush.Color := clBlack;
  Edge := X + Side * Quiet;
  for Y := 0 to FCode.Size - 1 do
    for X := 0 to FCode.Size - 1 do
      if FCode.Bits[X, Y] then
        pbCode.Canvas.FillRect(Edge + X * Side, (Y + Quiet) * Side, Edge + (X + 1) * Side, (Y + Quiet + 1) * Side);
end;

end.
