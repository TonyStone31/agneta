unit frmphonewinu;

{$mode ObjFPC}{$H+}

// All that has to do with the phone, in the order of a new one: the app, the
// connection, and the passwords. The main window does the work and sets the
// texts. This one does not block it, as nothing is synced while a dialog is
// open.

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, LCLType, ScrollPlace;

type

  { TfrmPhoneWin }

  TfrmPhoneWin = class(TForm)
    btnApp: TButton;
    btnConnect: TButton;
    btnForget: TButton;
    btnRename: TButton;
    btnSync: TButton;
    btnUpdate: TButton;
    chkSyncs: TCheckBox;
    chkUnlocks: TCheckBox;
    lblApp: TLabel;
    lblAppHead: TLabel;
    lblPhone: TLabel;
    lblPhoneHead: TLabel;
    lblSync: TLabel;
    lblSyncHead: TLabel;
    lstPhones: TListBox;
    pnlPhoneBtns: TPanel;
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
  private
    procedure Arrange;
  public
    // One line for each phone; the rest of the window is about the picked one.
    procedure ShowPhones(const Lines: array of string);
    // Its place, or -1 when there is no phone.
    function Picked: integer;
    // What there is to do once a phone is known here, with the picked one when
    // it opens the vault, with one that can be forgotten or renamed, and with
    // one that has an older app.
    procedure ShowParts(HasPhone, Connected, CanForget, CanRename, CanUpdate: boolean);
  end;

implementation

uses
  Math;

  {$R *.lfm}

  { TfrmPhoneWin }

procedure TfrmPhoneWin.Arrange;
begin
  PutInOrder([lstPhones, lblAppHead, lblApp, btnUpdate, btnApp, lblPhoneHead, lblPhone, chkUnlocks, btnConnect, pnlPhoneBtns, lblSyncHead, lblSync, chkSyncs, btnSync]);
end;

procedure TfrmPhoneWin.ShowPhones(const Lines: array of string);
var
  I, Was: integer;
begin
  if lstPhones.Count <> Length(Lines) then
  begin
    Was := lstPhones.ItemIndex;
    lstPhones.Items.Clear;
    for I := 0 to High(Lines) do
      lstPhones.Items.Add(Lines[I]);
    lstPhones.ItemIndex := EnsureRange(Was, 0, High(Lines));
  end;
  for I := 0 to High(Lines) do
    if lstPhones.Items[I] <> Lines[I] then
      lstPhones.Items[I] := Lines[I];
  // from the first phone on, so the window looks the same with one and with two
  if lstPhones.Visible <> (Length(Lines) > 0) then
  begin
    lstPhones.Visible := Length(Lines) > 0;
    Arrange;
  end;
end;

function TfrmPhoneWin.Picked: integer;
begin
  Result := lstPhones.ItemIndex;
  if (Result < 0) and (lstPhones.Count > 0) then
    Result := 0;
end;

procedure TfrmPhoneWin.ShowParts(HasPhone, Connected, CanForget, CanRename, CanUpdate: boolean);
begin
  btnConnect.Caption := BoolToStr(Connected, 'Connect another phone...', 'Connect a phone...');
  if (chkSyncs.Visible = HasPhone) and (pnlPhoneBtns.Visible = CanForget) and (btnRename.Visible = CanRename) and (btnUpdate.Visible = CanUpdate) then
    Exit;
  DisableAlign;
  try
    chkUnlocks.Visible := HasPhone;
    chkSyncs.Visible := HasPhone;
    btnSync.Visible := HasPhone;
    pnlPhoneBtns.Visible := CanForget;
    btnRename.Visible := CanRename;
    btnUpdate.Visible := CanUpdate;
    Arrange;
  finally
    EnableAlign;
  end;
end;

procedure TfrmPhoneWin.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key <> VK_ESCAPE) or (Shift <> []) then
    Exit;
  Key := 0;
  Close;
end;

end.
