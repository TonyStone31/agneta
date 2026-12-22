program agneta;

{$mode objfpc}{$H+}

uses
  {$IFDEF UNIX}
  cthreads,
  {$ENDIF}
  Hardening,
  FixedScrollBars, // before Interfaces: scroll bars that keep their width
  ProgramHome, // from a USB stick, the program runs from a copy of itself
  Interfaces, // this includes the LCL widgetset
  {$IFDEF LCLGTK3}
  Gtk3Int,
  {$ENDIF}
  Forms,
  frmmainu,
  frmaboutu,
  frmautoinputu;

  {$R *.res}

{$IFDEF WINDOWS}
// From a USB stick or a network folder, Windows loads the whole program first,
// so pulling the stick out cannot take pieces of it away.
{$SETPEFLAGS $0C00}
{$ENDIF}

begin
  {$IFDEF LCLGTK3}
  // the LCL must lay the window out for scroll bars of one width too
  GTK3WidgetSet.OverlayScrolling := False;
  {$ENDIF}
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
