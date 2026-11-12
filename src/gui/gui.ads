--  This package provides a set of convenience routines for putting characters
--  and strings out to the LCD.
--  This code was originally written for the Ada_Drivers_Library open source pakage
--  it has been intentionally modified and extended by me (Mason Ticehurst)
--  for use in the ENPM818M course

with BMP_Fonts; use BMP_Fonts;

with HAL.Bitmap;
with HAL.Framebuffer;
with HAL.Touch_Panel;
with Ada.Containers.Vectors;

package GUI is

   type Size is record
      Width  : Natural;
      Height : Natural;
   end record;

   Black       : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Black;
   Blue        : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Blue;
   Light_Blue  : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Light_Blue;
   Green       : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Green;
   Cyan        : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Cyan;
   Gray        : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Gray;
   Magenta     : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Magenta;
   Light_Green : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Light_Green;
   Brown       : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Brown;
   Red         : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Red;
   Orange      : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Orange;
   Yellow      : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.Yellow;
   White       : HAL.Bitmap.Bitmap_Color renames HAL.Bitmap.White;

   Default_Text_Color       : constant HAL.Bitmap.Bitmap_Color := White;
   Default_Background_Color : constant HAL.Bitmap.Bitmap_Color :=
     (Alpha => 255, Red => 16, Green => 25, Blue => 34);
   Default_Font : constant BMP_Font := Font16x24;

   --  Changes to these current values will appear on subsequent calls to the
   --  output routines.
   Current_Text_Color       : HAL.Bitmap.Bitmap_Color := Default_Text_Color;
   Current_Background_Color : HAL.Bitmap.Bitmap_Color :=
     Default_Background_Color;

   --  Changes the current font setting so that subsequent output is in the
   --  specified font.
   procedure Set_Font (To : BMP_Font);
   procedure Set_Orientation (To : HAL.Framebuffer.Display_Orientation);

   procedure Clear_Screen;
   procedure Begin_Frame;
   procedure End_Frame;

   --  These routines maintain a logical line and column, such that text will
   --  wrap around to the next "line" when necessary, as determined by the
   --  current orientation of the screen.
   procedure Put_Line
     (Msg : String; Color : HAL.Bitmap.Bitmap_Color := Default_Text_Color);

   procedure Put (Msg : String);

   procedure Put (Msg : Character);

   --  A subsequent call to Put or Put_Line will start printing characters at
   --  the beginning of the next line, wrapping around to the top of the LCD
   --  screen if necessary.
   procedure New_Line;

   --  Prints the character at the specified location. Has no other effect
   --  whatsoever, especially none on the state of the current logical line
   --  or logical column.
   procedure Put (X, Y : Natural; Msg : Character);

   --  Prints the string, starting at the specified location. Has no other
   --  effect whatsoever, especially none on the state of the current logical
   --  line or logical column. Does not wrap around.
   procedure Put (X, Y : Natural; Msg : String);

   procedure Draw_Filled_Circle
     (Point : HAL.Bitmap.Point; Radius : Natural;
      Color : HAL.Bitmap.Bitmap_Color);

   procedure Draw_Rectangle
     (Rect : HAL.Bitmap.Rect; Color : HAL.Bitmap.Bitmap_Color);

   procedure Draw_Rounded_Rectangle
     (Rect   : HAL.Bitmap.Rect; Color : HAL.Bitmap.Bitmap_Color;
      Radius : Natural; Thickness : Natural) with
      Pre => Rect.Position.X - Thickness >= 0;
   pragma Assertion_Policy (Pre => Check);

   procedure Fill_Rounded_Rectangle
     (Rect   : HAL.Bitmap.Rect; Color : HAL.Bitmap.Bitmap_Color;
      Radius : Natural);

   function MeasureText (Text : String; Font : BMP_Fonts.BMP_Font) return Size;
end GUI;
