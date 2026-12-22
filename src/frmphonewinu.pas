unit frmphonewinu;

{$mode ObjFPC}{$H+}

// All that has to do with the phone, in the order of a new one: the app, the
// connection, and the passwords. The main window does the work and sets the
// texts. This one does not block it, as nothing is synced while a dialog is
// open.

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, LCLType, ScrollPlace;

type

  { TfrmPhoneWin }

  TfrmPhoneWin = class(TForm)
    btnApp: TButton;
    btnConnect: TButton;
    btnForget: TButton;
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
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
  private
    procedure Arrange;
  public
    // One line for each phone; the rest of the window is about the picked one.
    // Not shown for a single phone.
    procedure ShowPhones(const Lines: array of string);
    // Its place, or -1 when there is no phone.
    function Picked: integer;
    // What there is to do with a connected phone, with one that can open the
    // vault, and with one that has an older app.
    procedure ShowParts(Connected, CanForget, CanUpdate: boolean);
  end;

implementation

uses
  Math;

  {$R *.lfm}

  { TfrmPhoneWin }

procedure TfrmPhoneWin.Arrange;
begin
  PutInOrder([lstPhones, lblAppHead, lblApp, btnUpdate, btnApp, lblPhoneHead, lblPhone, chkUnlocks, btnConnect, btnForget, lblSyncHead, lblSync, chkSyncs, btnSync]);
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
  if lstPhones.Visible <> (Length(Lines) > 1) then
  begin
    lstPhones.Visible := Length(Lines) > 1;
    Arrange;
  end;
end;

function TfrmPhoneWin.Picked: integer;
begin
  Result := lstPhones.ItemIndex;
  if (Result < 0) and (lstPhones.Count > 0) then
    Result := 0;
end;

procedure TfrmPhoneWin.ShowParts(Connected, CanForget, CanUpdate: boolean);
begin
  if (chkSyncs.Visible = Connected) and (btnForget.Visible = CanForget) and (btnUpdate.Visible = CanUpdate) then
    Exit;
  DisableAlign;
  try
    chkUnlocks.Visible := Connected;
    chkSyncs.Visible := Connected;
    btnSync.Visible := Connected;
    btnForget.Visible := CanForget;
    btnUpdate.Visible := CanUpdate;
    btnConnect.Caption := BoolToStr(Connected, 'Connect another phone...', 'Connect a phone...');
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
