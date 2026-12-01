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
   Default_Font : constant BMP_Font := Font12x12;

   --  Changes to these current values will appear on subsequent calls to the
   --  output routines.
   Current_Text_Color       : HAL.Bitmap.Bitmap_Color := Default_Text_Color;
   Current_Background_Color : HAL.Bitmap.Bitmap_Color :=
     Default_Background_Color;

   --  Switches the font used for all text drawn after this call.
   procedure Set_Font (To : BMP_Font);

   --  Rotates the display to the given orientation and clears the screen.
   procedure Set_Orientation (To : HAL.Framebuffer.Display_Orientation);

   --  Fills the screen with the background color and moves the cursor back
   --  to the top.
   procedure Clear_Screen;

   --  Holds off screen updates so a whole frame can be drawn before it shows.
   procedure Begin_Frame;

   --  Shows everything drawn since Begin_Frame on the screen at once.
   procedure End_Frame;

   --  Prints a line of text in the given color and moves to the next line.
   procedure Put_Line
     (Msg : String; Color : HAL.Bitmap.Bitmap_Color := Default_Text_Color);

   --  Prints text at the cursor, wrapping to the next line when it runs out
   --  of room.
   procedure Put (Msg : String);

   --  Prints a single character at the cursor.
   procedure Put (Msg : Character);

   --  Moves the cursor to the start of the next line.
   procedure New_Line;

   --  Draws a character at an exact pixel position without moving the
   --  cursor.
   procedure Put (X, Y : Natural; Msg : Character);

   --  Draws text at an exact pixel position without moving the cursor or
   --  wrapping.
   procedure Put (X, Y : Natural; Msg : String);

   --  Draws a solid circle centered on Point.
   procedure Draw_Filled_Circle
     (Point : HAL.Bitmap.Point; Radius : Natural;
      Color : HAL.Bitmap.Bitmap_Color);

   --  Fills a rectangle with a solid color.
   procedure Draw_Rectangle
     (Rect : HAL.Bitmap.Rect; Color : HAL.Bitmap.Bitmap_Color);

   --  Draws the outline of a rectangle with rounded corners.
   procedure Draw_Rounded_Rectangle
     (Rect   : HAL.Bitmap.Rect; Color : HAL.Bitmap.Bitmap_Color;
      Radius : Natural; Thickness : Natural) with
      Pre => Rect.Position.X - Thickness >= 0;
   pragma Assertion_Policy (Pre => Check);

   --  Fills a rectangle with rounded corners with a solid color.
   procedure Fill_Rounded_Rectangle
     (Rect   : HAL.Bitmap.Rect; Color : HAL.Bitmap.Bitmap_Color;
      Radius : Natural);

   --  Colors used by the progress bars unless others are given
   Default_Bar_Color   : constant HAL.Bitmap.Bitmap_Color := Cyan;
   Default_Track_Color : constant HAL.Bitmap.Bitmap_Color :=
     (Alpha => 255, Red => 40, Green => 52, Blue => 64);
   Default_Border_Color : constant HAL.Bitmap.Bitmap_Color := Gray;

   --  Draws a progress bar filled to Value out of Maximum, with the
   --  percentage written in the middle if Show_Percent is set.
   procedure Draw_Progress_Bar
     (Rect         : HAL.Bitmap.Rect; Value, Maximum : Long_Long_Integer;
      Color        : HAL.Bitmap.Bitmap_Color := Default_Bar_Color;
      Track        : HAL.Bitmap.Bitmap_Color := Default_Track_Color;
      Border       : HAL.Bitmap.Bitmap_Color := Default_Border_Color;
      Show_Percent : Boolean                 := True);

   --  Draws a bar with a sliding block for work of unknown size, where a
   --  higher Step moves the block further along.
   procedure Draw_Activity_Bar
     (Rect   : HAL.Bitmap.Rect; Step : Natural;
      Color  : HAL.Bitmap.Bitmap_Color := Default_Bar_Color;
      Track  : HAL.Bitmap.Bitmap_Color := Default_Track_Color;
      Border : HAL.Bitmap.Bitmap_Color := Default_Border_Color);

   --  Returns the row where the next line of text will be drawn.
   function Cursor_Y return Natural;

   --  Returns the height of one line of text in the current font.
   function Line_Height return Natural;

   --  Returns the width of the screen in pixels.
   function Screen_Width return Natural;

   --  Blank columns left on each side of lines written with Put and Put_Line
   Margin : constant Natural := 8;

   --  Returns the width available for text between the two margins.
   function Line_Width return Natural is (Screen_Width - 2 * Margin);

   --  Returns how wide Text is in the current font.
   function Text_Width (Text : String) return Natural;

   --  Returns the width and height of Text in the given font.
   function MeasureText (Text : String; Font : BMP_Fonts.BMP_Font) return Size;
end GUI;
