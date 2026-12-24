unit frmexportu;

{$mode ObjFPC}{$H+}

// What to export, what will be missing, and the master password once more.

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Dialogs, InkEdit, InkLabel, InkPage, InfoBar, VaultStore, VaultExport, frmpasswordinputu;

type

  { TfrmExport }

  TfrmExport = class(TForm)
    btnCancel: TButton;
    btnExport: TButton;
    chkFiles: TCheckBox;
    dlgSave: TSaveDialog;
    edtPassword: TInkEdit;
    lblPassword: TLabel;
    lblTitle: TLabel;
    pnlInfo: TPanel;
    pnlLowBtns: TPanel;
    pgFacts: TInkPage;
    rbBitwarden: TRadioButton;
    rbCsv: TRadioButton;
    procedure btnExportClick(Sender: TObject);
    procedure ChoiceChange(Sender: TObject);
    procedure edtPasswordKeyPress(Sender: TObject; var Key: char);
    procedure FormCreate(Sender: TObject);
  private
    FBar: TInfoBar;
    FOnCheck: TPasswordCheck;
    FVault: TVault;
  public
    procedure Prepare(AVault: TVault; OnCheck: TPasswordCheck);
    function ChosenFormat: TExportFormat;
    // The name from dlgSave with the ending of the format.
    function FileName: string;
  end;

implementation

{$R *.lfm}

{ TfrmExport }

procedure TfrmExport.FormCreate(Sender: TObject);
begin
  FBar := TInfoBar.Create(Self);
  FBar.Control := pnlInfo;
  FBar.ShowCloseButton := False;
end;

procedure TfrmExport.Prepare(AVault: TVault; OnCheck: TPasswordCheck);
begin
  FVault := AVault;
  FOnCheck := OnCheck;
  ChoiceChange(nil);
end;

function TfrmExport.ChosenFormat: TExportFormat;
begin
  if rbCsv.Checked then
    Result := xfCsv
  else
    Result := xfBitwarden;
end;

function TfrmExport.FileName: string;
begin
  Result := dlgSave.FileName;
  if ExtractFileExt(Result) = '' then
    Result := Result + ExportExtension[ChosenFormat];
end;

procedure TfrmExport.ChoiceChange(Sender: TObject);
var
  Exporter: TVaultExport;
  Missing: TStringList;
  Html, Line: string;
  Count: integer;
begin
  if FVault = nil then
    Exit;
  Missing := TStringList.Create;
  Exporter := TVaultExport.Create(FVault, ChosenFormat);
  try
    Exporter.LeftOut(Missing);
    Count := Exporter.AttachmentCount;
  finally
    Exporter.Free;
  end;
  try
    chkFiles.Enabled := Count > 0;
    chkFiles.Caption := Format('Save the attached files too (%d)', [Count]);
    if (Count > 0) and not chkFiles.Checked then
      Missing.Insert(0, Format('Attached files: %d, unless you tick them above.', [Count]));
    Html := '<p class="warn"><b>Anybody who gets this file can read all your passwords.</b> It is not encrypted. ' +
      'Do not mail it or keep it in a folder that is synced, and delete it once the other program has it.</p>';
    if chkFiles.Checked then
      Html := Html + '<p>The attached files go into a folder beside the file. They are not encrypted there either.</p>';
    if Missing.Count > 0 then
    begin
      Html := Html + '<h3>What does not come along</h3><ul>';
      for Line in Missing do
        Html := Html + '<li>' + Line + '</li>';
      Html := Html + '</ul>';
    end;
    pgFacts.LoadHTML(Html);
  finally
    Missing.Free;
  end;
end;

procedure TfrmExport.btnExportClick(Sender: TObject);
var
  Problem: string;
begin
  if FOnCheck(edtPassword.Text, Problem) then
  begin
    ModalResult := mrOk;
    Exit;
  end;
  if edtPassword.Text = '' then
    Problem := 'Type the master password.';
  FBar.Show(Problem, mtWarning, [], 'check');
  edtPassword.SelectAll;
  edtPassword.SetFocus;
end;

procedure TfrmExport.edtPasswordKeyPress(Sender: TObject; var Key: char);
begin
  if Key = #13 then
  begin
    Key := #0;
    btnExportClick(nil);
  end;
end;

end.
