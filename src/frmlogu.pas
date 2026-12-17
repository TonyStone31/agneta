unit frmlogu;

{$mode ObjFPC}{$H+}

// What Agneta did. It stays open beside the main window.

interface

uses
  Classes, SysUtils, Forms, Controls, LCLType, InkPage;

type

  { TfrmLog }

  TfrmLog = class(TForm)
    pgLog: TInkPage;
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
  end;

implementation

{$R *.lfm}

procedure TfrmLog.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key <> VK_ESCAPE) or (Shift <> []) then
    Exit;
  Key := 0;
  Close;
end;

end.
