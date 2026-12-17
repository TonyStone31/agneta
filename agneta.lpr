program agneta;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Hardening,
  Interfaces, // this includes the LCL widgetset
  Forms,
  frmmainu,
  frmaboutu,
  frmautoinputu;

  {$R *.res}

begin
  RequireDerivedFormResource := True;
  Application.Title := 'Agneta';
  Application.Scaled := True;
  Application.Initialize;
  Application.ShowMainForm := False;
  Application.CreateForm(TfrmMain, frmMain);
  Application.CreateForm(TfrmAbout, frmAbout);
  Application.CreateForm(TfrmAutoInput, frmAutoInput);
  Application.Run;
end.
