unit frmpasswordinputu;

{$mode ObjFPC}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Dialogs,
  InkEdit, InfoBar, PhoneJob, PhoneLink, UnlockShow;

type
  // Tries a password.  False, with a message for the strip, keeps the dialog
  // open so the user can try again.
  TPasswordCheck = function(const APassword: string; out AMessage: string): boolean of object;
  // The same for what the phone sent.
  TSecretCheck = function(const Secret: TBytes; out AMessage: string): boolean of object;

  { TfrmPasswordInput }

  TfrmPasswordInput = class(TForm)
    btnCancel: TButton;
    btnUnlock: TButton;
    edtPassword: TInkEdit;
    lblTitle: TLabel;
    lblPassword: TLabel;
    lblNumber: TLabel;
    lblPhone: TLabel;
    btnAskAgain: TButton;
    pnlInfo: TPanel;
    pnlLowBtns: TPanel;
    pnlPhone: TPanel;
    tmrPhone: TTimer;
    procedure btnAskAgainClick(Sender: TObject);
    procedure btnUnlockClick(Sender: TObject);
    procedure edtPasswordKeyPress(Sender: TObject; var Key: char);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure tmrPhoneTimer(Sender: TObject);
  private
    FJob: TUnlockJob;
    FPhone: TPhone;
    FOnSecret: TSecretCheck;
    FBar: TInfoBar;
    FOnCheck: TPasswordCheck;
    FBusy: TUnlockShow;
    FAskedAt: QWord;
    procedure ShowBusy(On: boolean);
  public
    // In the middle of the program when Target is empty.
    procedure PositionNear(const Target: TRect);
    // Asks the phone while the dialog is open; the password works meanwhile.
    // Call it before PositionNear, as it needs room.
    procedure AskPhone(const APhone: TPhone; OnSecret: TSecretCheck);
    property OnCheck: TPasswordCheck read FOnCheck write FOnCheck;
  end;

implementation

uses
  Math;

  {$R *.lfm}

  { TfrmPasswordInput }

procedure TfrmPasswordInput.FormCreate(Sender: TObject);
begin
  edtPassword.Text := '';
  FBar := TInfoBar.Create(Self);
  FBar.Control := pnlInfo;
  FBar.ShowCloseButton := False;
  pnlPhone.Visible := False;
  Height := Height - pnlPhone.Height;
  // the same picture as while the vault opens, till the phone shows a number
  FBusy := TUnlockShow.Create(Self);
  FBusy.Visible := False;
  FBusy.Align := alClient;
  FBusy.BorderSpacing.Around := Scale96ToForm(6);
  FBusy.Parent := pnlPhone;
end;

procedure TfrmPasswordInput.ShowBusy(On: boolean);
begin
  lblNumber.Visible := not On;
  if On then
    FBusy.Start
  else
    FBusy.Stop;
  FBusy.Visible := On;
end;

procedure TfrmPasswordInput.FormDestroy(Sender: TObject);
begin
  FJob.Drop;
end;

procedure TfrmPasswordInput.AskPhone(const APhone: TPhone; OnSecret: TSecretCheck);
begin
  FPhone := APhone;
  FOnSecret := OnSecret;
  Height := Height + pnlPhone.Height;
  pnlPhone.Visible := True;
  btnAskAgainClick(nil);
end;

procedure TfrmPasswordInput.btnAskAgainClick(Sender: TObject);
begin
  FJob.Drop;
  FJob := nil;
  btnAskAgain.Visible := False;
  lblNumber.Caption := '';
  lblPhone.Caption := Format('or with the phone: looking for %s...', [FPhone.Name]);
  FJob := TUnlockJob.Create(FPhone);
  FAskedAt := GetTickCount64;
  ShowBusy(True);
  tmrPhone.Enabled := True;
end;

procedure TfrmPasswordInput.tmrPhoneTimer(Sender: TObject);
var
  Msg: string;
begin
  case FJob.Step of
    psCalling, psWaiting:
    begin
      if FJob.Connected then
        lblPhone.Caption := Format('or with the phone: connected to %s, agreeing on a key...', [FPhone.Name])
      else if GetTickCount64 - FAskedAt > 4000 then
        lblPhone.Caption := Format('or with the phone: still looking for %s. Is it near, with Bluetooth on?', [FPhone.Name]);
      Exit;
    end;
    psNumber:
    begin
      if FBusy.Visible then
        ShowBusy(False);
      lblPhone.Caption := Format('or with the phone: if %s shows this number, unlock there:', [FPhone.Name]);
      lblNumber.Caption := FJob.Number;
      Exit;
    end;
    psDone:
      if FOnSecret(FJob.Secret, Msg) then
        ModalResult := mrOk;
    psFailed: Msg := FJob.Problem;
  end;
  tmrPhone.Enabled := False;
  ShowBusy(False);
  if ModalResult = mrOk then
    Exit;
  lblNumber.Caption := '';
  lblPhone.Caption := Msg;
  btnAskAgain.Visible := True;
end;

procedure TfrmPasswordInput.btnUnlockClick(Sender: TObject);
var
  Msg: string;
begin
  if edtPassword.Text = '' then
  begin
    FBar.Show('Enter the master password.', mtWarning, [], 'check');
    edtPassword.SetFocus;
    Exit;
  end;
  if FOnCheck(edtPassword.Text, Msg) then
  begin
    ModalResult := mrOk;
    Exit;
  end;
  FBar.Show(Msg, mtError, [], 'check');
  edtPassword.SelectAll;
  edtPassword.SetFocus;
end;

procedure TfrmPasswordInput.edtPasswordKeyPress(Sender: TObject; var Key: char);
begin
  if Key = #13 then
  begin
    Key := #0;
    btnUnlockClick(nil);
  end;
end;

procedure TfrmPasswordInput.PositionNear(const Target: TRect);
var
  Area: TRect;
begin
  if Target.IsEmpty then
  begin
    if (Application.MainForm <> nil) and Application.MainForm.IsVisible then
      Position := poMainFormCenter
    else
      Position := poScreenCenter;
    Exit;
  end;
  // The top-left corner of the target window, kept on its monitor.
  Position := poDesigned;
  Area := Screen.MonitorFromPoint(Target.TopLeft).BoundsRect;
  Left := EnsureRange(Target.Left, Area.Left, Max(Area.Left, Area.Right - Width));
  Top := EnsureRange(Target.Top, Area.Top, Max(Area.Top, Area.Bottom - Height));
end;

end.
