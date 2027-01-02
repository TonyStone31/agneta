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
  TSecretCheck = function(const Phone: TPhone; const Secret: TBytes; out AMessage: string): boolean of object;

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
    btnOtherPhone: TButton;
    pnlInfo: TPanel;
    pnlLowBtns: TPanel;
    pnlPhone: TPanel;
    pnlWays: TPanel;
    btnKey: TButton;
    btnWords: TButton;
    tmrPhone: TTimer;
    procedure btnAskAgainClick(Sender: TObject);
    procedure btnOtherPhoneClick(Sender: TObject);
    procedure btnUnlockClick(Sender: TObject);
    procedure edtPasswordKeyPress(Sender: TObject; var Key: char);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure tmrPhoneTimer(Sender: TObject);
  private
    FJob: TUnlockJob;
    FPhones: TPhones;
    FAt, FTried: integer;     // the one being asked, and how many gave no way in
    FReached: boolean;        // one of them answered, even if with a no
    FPhone: TPhone;
    FOnSecret: TSecretCheck;
    FBar: TInfoBar;
    FOnCheck: TPasswordCheck;
    FBusy: TUnlockShow;
    FAskedAt: QWord;
    procedure ShowBusy(On: boolean);
    procedure AskNow;
  public
    // In the middle of the program when Target is empty.
    procedure PositionNear(const Target: TRect);
    // Asks the first phone while the dialog is open, and the next one when it is
    // not reached or does not unlock; the password works meanwhile.
    // Call it before PositionNear, as it needs room. Without AtOnce it waits for
    // the button.
    procedure AskPhones(const Phones: TPhones; OnSecret: TSecretCheck; AtOnce: boolean = True);
    // Buttons for the other ways, before PositionNear too. ShowModal then gives
    // mrYes for the security key and mrRetry for the recovery words.
    procedure OfferWays(Key, Words: boolean);
    property OnCheck: TPasswordCheck read FOnCheck write FOnCheck;
  end;

implementation

uses
  WindowPlace;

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

procedure TfrmPasswordInput.AskPhones(const Phones: TPhones; OnSecret: TSecretCheck; AtOnce: boolean);
begin
  FPhones := Phones;
  FOnSecret := OnSecret;
  Height := Height + pnlPhone.Height;
  pnlPhone.Visible := True;
  if AtOnce then
  begin
    btnAskAgainClick(nil);
    Exit;
  end;
  ShowBusy(False);
  lblNumber.Caption := '';
  lblPhone.Caption := 'Or use the phone.';
  btnAskAgain.Visible := True;
end;

procedure TfrmPasswordInput.OfferWays(Key, Words: boolean);
begin
  if not (Key or Words) then
    Exit;
  Height := Height + pnlWays.Height;
  btnKey.Visible := Key;
  btnWords.Visible := Words;
  if not Key then
    btnWords.Left := btnKey.Left;
  pnlWays.Visible := True;
end;

procedure TfrmPasswordInput.btnAskAgainClick(Sender: TObject);
begin
  FTried := 0;
  FReached := False;
  AskNow;
end;

procedure TfrmPasswordInput.btnOtherPhoneClick(Sender: TObject);
begin
  FAt := (FAt + 1) mod Length(FPhones);
  // the person chose this one, so it does not go on to another by itself
  FTried := Length(FPhones);
  FReached := False;
  AskNow;
end;

procedure TfrmPasswordInput.AskNow;
begin
  FPhone := FPhones[FAt];
  btnOtherPhone.Visible := Length(FPhones) > 1;
  if btnOtherPhone.Visible then
    btnOtherPhone.Caption := 'Ask ' + FPhones[(FAt + 1) mod Length(FPhones)].Name;
  FJob.Drop;
  FJob := nil;
  btnAskAgain.Visible := False;
  lblNumber.Caption := '';
  lblPhone.Caption := Format('Or use the phone. Looking for %s...', [FPhone.Name]);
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
        lblPhone.Caption := Format('Or use the phone. %s is connected...', [FPhone.Name])
      else if GetTickCount64 - FAskedAt > 4000 then
        lblPhone.Caption := Format('Or use the phone. Still looking for %s. Is it near, with Bluetooth on?', [FPhone.Name]);
      Exit;
    end;
    psNumber:
    begin
      if FBusy.Visible then
        ShowBusy(False);
      lblPhone.Caption := Format('Or use the phone. If %s shows this number, unlock there:', [FPhone.Name]);
      lblNumber.Caption := FJob.Number;
      Exit;
    end;
    psDone:
      if FOnSecret(FPhone, FJob.Secret, Msg) then
        ModalResult := mrOk;
    psFailed:
    begin
      Inc(FTried);
      FReached := FReached or FJob.Connected;
      // a phone that says no or lost its key leaves the next one to try, unless
      // the person picked this one; what it said stays in the strip
      if FTried < Length(FPhones) then
      begin
        if FJob.Connected then
          FBar.Show(FPhone.Name + ': ' + FJob.Problem, mtWarning, [], 'check');
        FAt := (FAt + 1) mod Length(FPhones);
        AskNow;
        Exit;
      end;
      Msg := FJob.Problem;
      if (FTried = Length(FPhones)) and (FTried > 1) and not FReached then
        Msg := 'No phone was reached. Is one near, with Bluetooth on?';
    end;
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
    FBar.Show('Type the master password.', mtWarning, [], 'check');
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
begin
  if Target.IsEmpty then
  begin
    if (Application.MainForm <> nil) and Application.MainForm.IsVisible then
      Position := poMainFormCenter
    else
      Position := poScreenCenter;
    Exit;
  end;
  PlaceNear(Self, Target);
end;

end.
