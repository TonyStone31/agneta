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
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
  public
    // What there is to do with a connected phone, with one that can open the
    // vault, and with one that has an older app.
    procedure ShowParts(Connected, CanForget, CanUpdate: boolean);
  end;

implementation

{$R *.lfm}

{ TfrmPhoneWin }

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
    btnConnect.Caption := BoolToStr(Connected, 'Connect again, or another phone...', 'Connect a phone...');
    PutInOrder([lblAppHead, lblApp, btnUpdate, btnApp, lblPhoneHead, lblPhone, chkUnlocks, btnConnect, btnForget, lblSyncHead, lblSync, chkSyncs, btnSync]);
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
