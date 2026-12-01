--  This code was originally written for the Ada_Drivers_Library open source pakage
--  it has been intentionally modified and extended by me (Mason Ticehurst)
--  for use in the ENPM818M course
with GUI;
with System.Storage_Elements; use System.Storage_Elements;
with HAL;
with STM32.Board;             use STM32.Board;
with STM32.DMA2D;
with Bitmapped_Drawing;
with Bitmap_Color_Conversion; use Bitmap_Color_Conversion;
with Memory_Mapped_Bitmap;

package body GUI is

   --  We don't make the current font visible to clients because changing it
   --  requires recomputation of the screen layout (eg the char height) and
   --  issuance of commands to the LCD component driver (eg to refill).

   Current_Font : BMP_Font := Default_Font;

   Height_Margin : constant Natural := 2;

   Char_Height : Natural :=
     BMP_Fonts.Char_Height (Current_Font) + Height_Margin;

   --  The last "line" on the LCD where a char of this current font size can be
   --  printed
   Max_Height : Natural := LCD_Natural_Height - Char_Height;

   --  The current "line" that the text will appear upon. Note this wraps
   --  around to the top of the screen.
   Current_Y : Natural := 0;

   --  Where the next character on the current line goes
   Cursor_X : Natural := Margin;

   Initialized : Boolean := False;
   Auto_Update : Boolean := True;

   --  Presents the hidden buffer, unless a frame is being batched.
   procedure Refresh with
      Inline;

      --  The font's cells are much wider than most of its letters: in the
      --  12x12 font most are 5 to 7 pixels wide. Text is laid out by the
      --  columns that hold each letter's ink instead, with Gap blank columns
      --  between letters, and a space a third of a cell wide.
   type Span is record
      First : Natural;   --  First column of the cell drawn
      Width : Natural;   --  Columns the character takes, gap included
   end record;

   function Gap (Font : BMP_Font) return Natural is
     (if Font = Font8x8 then 1 else 2);

   function Columns (Font : BMP_Font; C : Character) return Span;

   function Advance (Font : BMP_Font; C : Character) return Natural is
     (Columns (Font, C).Width);

   function Width_Of (Text : String; Font : BMP_Font) return Natural;

   --  Draws the columns of Msg's cell that Columns gives, at X
   procedure Draw_Char (X, Y : Natural; Msg : Character);

   --  Determins the max height and width for the specified font, given the
   --  current LCD orientation
   procedure Recompute_Screen_Dimensions (Font : BMP_Font);

   --  Ensures that the LCD display is initialized and DMA2D
   --  is up and running
   procedure Check_Initialized with
      Inline;

      --  Puts a new String in the frame buffer
   procedure Internal_Put (Msg : String);

   --  Puts a new character in the frame buffer.
   procedure Internal_Put (Msg : Character);

   -----------------------
   -- Check_Initialized --
   -----------------------

   procedure Check_Initialized is
   begin
      if Initialized then
         return;
      end if;

      Initialized := True;

      if Display.Initialized then
         --  Ensure we use polling here: LCD_Std_Out may be called from the
         --  Last chance handler, and we don't want unexpected tasks or
         --  protected objects calling an entry not meant for that
         Display.Set_Mode (HAL.Framebuffer.Polling);
      else
         Display.Initialize (Mode => HAL.Framebuffer.Polling);
         Display.Initialize_Layer (1, HAL.Bitmap.RGB_565);
         Clear_Screen;
      end if;
   end Check_Initialized;

   ---------------------------------
   -- Recompute_Screen_Dimensions --
   ---------------------------------

   procedure Recompute_Screen_Dimensions (Font : BMP_Font) is
   begin
      Check_Initialized;
      Char_Height := BMP_Fonts.Char_Height (Font);
      Max_Height  := Display.Height - Char_Height - 1;
   end Recompute_Screen_Dimensions;

   --------------
   -- Set_Font --
   --------------

   procedure Set_Font (To : BMP_Font) is
   begin
      Current_Font := To;
      Recompute_Screen_Dimensions (Current_Font);
   end Set_Font;

   ---------------------
   -- Set_Orientation --
   ---------------------

   procedure Set_Orientation (To : HAL.Framebuffer.Display_Orientation) is
   begin
      Display.Set_Orientation (To);
      Recompute_Screen_Dimensions (Current_Font);
      Clear_Screen;
   end Set_Orientation;

   -------------
   -- Refresh --
   -------------

   procedure Refresh is
   begin
   -- Only update the display if we are not in a Begin_Frame / End_Frame block
      if Auto_Update then
         Display.Update_Layer (1, True);
      end if;
   end Refresh;

   -----------------
   -- Begin_Frame --
   -----------------

   procedure Begin_Frame is
   begin
      Check_Initialized;
      -- Don't allow display to update until End_Frame is called
      Auto_Update := False;
   end Begin_Frame;

   ---------------
   -- End_Frame --
   ---------------

   procedure End_Frame is
   begin
      -- Force display refresh
      Auto_Update := True;
      Refresh;
   end End_Frame;

   ------------------
   -- Clear_Screen --
   ------------------

   procedure Clear_Screen is
   begin
      Check_Initialized;
      Display.Hidden_Buffer (1).Set_Source (Current_Background_Color);
      Display.Hidden_Buffer (1).Fill;
      Current_Y := 0;
      Cursor_X  := Margin;
      Refresh;
   end Clear_Screen;

   ------------------
   -- Internal_Put --
   ------------------

   procedure Internal_Put (Msg : String) is
   begin
      for C of Msg loop
         if C = ASCII.LF then
            New_Line;
         else
            Internal_Put (C);
         end if;
      end loop;
   end Internal_Put;

   ---------
   -- Put --
   ---------

   procedure Put (Msg : String) is
   begin
      Internal_Put (Msg);
      Refresh;
   end Put;

   -------------
   -- Columns --
   -------------

   --  The columns of C's cell that hold ink, with no gap. Width is 0 for a
   --  character with none.
   function Ink (Font : BMP_Font; C : Character) return Span is
      use type HAL.UInt16;

      First : Natural := Natural'Last;
      Last  : Natural := 0;
   begin
      for W in 0 .. BMP_Fonts.Char_Width (Font) - 1 loop
         for H in 0 .. BMP_Fonts.Char_Height (Font) - 1 loop
            if (BMP_Fonts.Data (Font, C, H) and BMP_Fonts.Mask (Font, W)) /= 0
            then
               First := Natural'Min (First, W);
               Last  := W;
               exit;
            end if;
         end loop;
      end loop;

      return
        (if First = Natural'Last then (First => 0, Width => 0)
         else (First => First, Width => Last - First + 1));
   end Ink;

   --  The widest digit's ink in each font, found when first needed (0
   --  until then). All digits take this width, so that numbers that change
   --  on screen, such as a byte count, do not shift sideways.
   Digit_Widths : array (BMP_Font) of Natural := (others => 0);

   function Digit_Width (Font : BMP_Font) return Natural is
   begin
      if Digit_Widths (Font) = 0 then
         for D in Character range '0' .. '9' loop
            Digit_Widths (Font) :=
              Natural'Max (Digit_Widths (Font), Ink (Font, D).Width);
         end loop;
      end if;
      return Digit_Widths (Font);
   end Digit_Width;

   function Columns (Font : BMP_Font; C : Character) return Span is
      Glyph : constant Span := Ink (Font, C);
   begin
      if Glyph.Width = 0 then
         return (First => 0, Width => BMP_Fonts.Char_Width (Font) / 3);

      elsif C in '0' .. '9' then
         --  Centred in the widest digit's width
         return
           (First =>
              Natural'Max
                (Glyph.First - (Digit_Width (Font) - Glyph.Width) / 2, 0),
            Width => Digit_Width (Font) + Gap (Font));
      end if;

      return (First => Glyph.First, Width => Glyph.Width + Gap (Font));
   end Columns;

   --------------
   -- Width_Of --
   --------------

   function Width_Of (Text : String; Font : BMP_Font) return Natural is
      Total : Natural := 0;
   begin
      for C of Text loop
         Total := Total + Advance (Font, C);
      end loop;
      return Total;
   end Width_Of;

   ---------------
   -- Draw_Char --
   ---------------

   --  The bitmap library draws a character one pixel at a time, through two
   --  dispatching calls, two color conversions and a wait for the DMA2D for
   --  every pixel: a few hundred cycles each, which made a frame take about
   --  200 ms and left the FTP task, which runs below the main loop, almost
   --  no time. For the screen's usual format, the rows of the character are
   --  written straight into the frame buffer instead.
   procedure Draw_Char (X, Y : Natural; Msg : Character) is
      use type HAL.UInt16;
      use type HAL.Bitmap.Bitmap_Color_Mode;

      Buffer : HAL.Bitmap.Bitmap_Buffer'Class renames
        Display.Hidden_Buffer (1).all;
      Cell   : constant Span    := Columns (Current_Font, Msg);
      Width  : constant Natural := Cell.Width;
      Height : constant Natural := BMP_Fonts.Char_Height (Current_Font);
   begin
      Check_Initialized;

      if Buffer in Memory_Mapped_Bitmap.Memory_Mapped_Bitmap_Buffer'Class
        and then Buffer.Color_Mode = HAL.Bitmap.RGB_565
        and then not Buffer.Swapped and then X + Width <= Buffer.Width
        and then Y + Height <= Buffer.Height
      then
         declare
            Mapped : Memory_Mapped_Bitmap.Memory_Mapped_Bitmap_Buffer'
              Class renames
              Memory_Mapped_Bitmap.Memory_Mapped_Bitmap_Buffer'Class (Buffer);
            Fore : constant HAL.UInt16 :=
              HAL.UInt16
                (Bitmap_Color_To_Word
                   (HAL.Bitmap.RGB_565, Current_Text_Color));
            Back : constant HAL.UInt16 :=
              HAL.UInt16
                (Bitmap_Color_To_Word
                   (HAL.Bitmap.RGB_565, Current_Background_Color));

            type Row is array (0 .. Width - 1) of HAL.UInt16;
         begin
            --  The DMA2D may still be filling the buffer, as Clear_Screen
            --  only starts it
            STM32.DMA2D.DMA2D_Wait_Transfer;

            for H in 0 .. Height - 1 loop
               declare
                  Pixels : Row with
                     Import,
                     Volatile,
                     Address => Mapped.Addr +
                     Storage_Offset (((Y + H) * Mapped.Actual_Width + X) * 2);
                  Bits : constant HAL.UInt16 :=
                    BMP_Fonts.Data (Current_Font, Msg, H);
               begin
                  for W in Row'Range loop
                     Pixels (W) :=
                       (if
                          Cell.First + W < BMP_Fonts.Char_Width (Current_Font)
                          and then
                            (Bits and
                             BMP_Fonts.Mask (Current_Font, Cell.First + W)) /=
                            0
                        then Fore
                        else Back);
                  end loop;
               end;
            end loop;
         end;

      else
         Bitmapped_Drawing.Draw_Char
           (Buffer, Start => (Integer'Max (X - Cell.First, 0), Y), Char => Msg,
            Font          => Current_Font,
            Foreground    =>
              Bitmap_Color_To_Word (Buffer.Color_Mode, Current_Text_Color),
            Background =>
              Bitmap_Color_To_Word
                (Buffer.Color_Mode, Current_Background_Color));
      end if;
   end Draw_Char;

   ---------
   -- Put --
   ---------

   procedure Internal_Put (Msg : Character) is
      Width : constant Natural := Advance (Current_Font, Msg);
   begin
      if Cursor_X + Width > Display.Width - Margin then
         --  go to the next line down
         Current_Y := Current_Y + Char_Height;
         if Current_Y > Max_Height then
            Current_Y := 0;
         end if;
         --  and start at beginning of the line
         Cursor_X := Margin;
      end if;

      Draw_Char (Cursor_X, Current_Y, Msg);
      Cursor_X := Cursor_X + Width;
   end Internal_Put;

   ---------
   -- Put --
   ---------

   procedure Put (Msg : Character) is
   begin
      Internal_Put (Msg);
      Refresh;
   end Put;

   --------------
   -- New_Line --
   --------------

   procedure New_Line is
   begin
      Cursor_X := Margin; -- next char printed starts a new line
      if Current_Y + Char_Height > Max_Height then
         Current_Y := 0;
      else
         Current_Y := Current_Y + Char_Height + Height_Margin;
      end if;
   end New_Line;

   --------------
   -- Put_Line --
   --------------

   procedure Put_Line
     (Msg : String; Color : HAL.Bitmap.Bitmap_Color := Default_Text_Color)
   is
   begin
      Current_Text_Color := Color;
      Put (Msg);
      New_Line;
      Current_Text_Color := Default_Text_Color;
   end Put_Line;

   ---------
   -- Put --
   ---------

   procedure Put (X, Y : Natural; Msg : Character) is
   begin
      Draw_Char (X, Y, Msg);
   end Put;

   ---------
   -- Put --
   ---------

   procedure Put (X, Y : Natural; Msg : String) is
      Next_X : Natural := X;
   begin
      for C of Msg loop
         Draw_Char (Next_X, Y, C);
         Next_X := Next_X + Advance (Current_Font, C);
      end loop;
   end Put;

   ------------------------
   -- Draw_Filled_Circle --
   ------------------------

   procedure Draw_Filled_Circle
     (Point : HAL.Bitmap.Point; Radius : Natural;
      Color : HAL.Bitmap.Bitmap_Color)
   is
   begin
      HAL.Bitmap.Set_Source
        (Buffer => Display.Hidden_Buffer (1).all, ARGB => Color);

      HAL.Bitmap.Fill_Circle
        (Buffer => Display.Hidden_Buffer (1).all, Center => Point,
         Radius => Radius);
   end Draw_Filled_Circle;

   --------------------
   -- Draw_Rectangle --
   --------------------
   procedure Draw_Rectangle
     (Rect : HAL.Bitmap.Rect; Color : HAL.Bitmap.Bitmap_Color)
   is
   begin
      HAL.Bitmap.Set_Source
        (Buffer => Display.Hidden_Buffer (1).all, ARGB => Color);
      HAL.Bitmap.Fill_Rect
        (Buffer => Display.Hidden_Buffer (1).all, Area => Rect);
   end Draw_Rectangle;

   ----------------------------
   -- Draw_Rounded_Rectangle --
   ----------------------------
   procedure Draw_Rounded_Rectangle
     (Rect   : HAL.Bitmap.Rect; Color : HAL.Bitmap.Bitmap_Color;
      Radius : Natural; Thickness : Natural)
   is
   begin
      HAL.Bitmap.Set_Source
        (Buffer => Display.Hidden_Buffer (1).all, ARGB => Color);
      HAL.Bitmap.Draw_Rounded_Rect
        (Buffer => Display.Hidden_Buffer (1).all, Area => Rect,
         Radius => Radius, Thickness => Thickness);
   end Draw_Rounded_Rectangle;

   ----------------------------
   -- Fill_Rounded_Rectangle --
   ----------------------------
   procedure Fill_Rounded_Rectangle
     (Rect   : HAL.Bitmap.Rect; Color : HAL.Bitmap.Bitmap_Color;
      Radius : Natural)
   is
   begin
      HAL.Bitmap.Set_Source
        (Buffer => Display.Hidden_Buffer (1).all, ARGB => Color);
      HAL.Bitmap.Fill_Rounded_Rect
        (Buffer => Display.Hidden_Buffer (1).all, Area => Rect,
         Radius => Radius);
   end Fill_Rounded_Rectangle;

   ---------------
   -- Draw_Track --
   ---------------

   --  Draws a bar's border and empty track, and returns the area inside
   --  the border, which is empty when Rect is too small to have one
   function Draw_Track
     (Rect : HAL.Bitmap.Rect; Track, Border : HAL.Bitmap.Bitmap_Color)
      return HAL.Bitmap.Rect
   is
   begin
      Check_Initialized;
      Draw_Rectangle (Rect, Border);

      if Rect.Width <= 2 or else Rect.Height <= 2 then
         return (Position => Rect.Position, Width => 0, Height => 0);
      end if;

      return
        Inside : constant HAL.Bitmap.Rect :=
          (Position => (Rect.Position.X + 1, Rect.Position.Y + 1),
           Width    => Rect.Width - 2, Height => Rect.Height - 2)
      do
         Draw_Rectangle (Inside, Track);
      end return;
   end Draw_Track;

   ----------------
   -- Draw_Label --
   ----------------

   --  Writes Text centred in Area in Font, setting only the pixels of the
   --  letters so that whatever is behind them shows through. Pixels left of
   --  Split are drawn in Left_Color, the others in Right_Color.
   procedure Draw_Label
     (Area : HAL.Bitmap.Rect; Text : String; Font : BMP_Font; Split : Natural;
      Left_Color, Right_Color : HAL.Bitmap.Bitmap_Color)
   is
      use type HAL.UInt16;

      --  Without the gap after the last letter, so that it is centred
      Total  : constant Natural := Width_Of (Text, Font) - Gap (Font);
      Height : constant Natural := BMP_Fonts.Char_Height (Font);
      Left   : constant Integer := Area.Position.X + (Area.Width - Total) / 2;
      Top : constant Integer := Area.Position.Y + (Area.Height - Height) / 2;
      Pen    : Integer          := Left;
      X      : Integer;
   begin
      if Total > Area.Width or else Height > Area.Height then
         return;   --  Does not fit
      end if;

      for C of Text loop
         declare
            Cell : constant Span := Columns (Font, C);
         begin
            for H in 0 .. Height - 1 loop
               for W in Cell.First .. BMP_Fonts.Char_Width (Font) - 1 loop
                  if
                    (BMP_Fonts.Data (Font, C, H) and
                     BMP_Fonts.Mask (Font, W)) /=
                    0
                  then
                     X := Pen + W - Cell.First;
                     Display.Hidden_Buffer (1).Set_Pixel
                       ((X, Top + H),
                        (if X < Split then Left_Color else Right_Color));
                  end if;
               end loop;
            end loop;
            Pen := Pen + Cell.Width;
         end;
      end loop;
   end Draw_Label;

   -----------------------
   -- Draw_Progress_Bar --
   -----------------------

   procedure Draw_Progress_Bar
     (Rect         : HAL.Bitmap.Rect; Value, Maximum : Long_Long_Integer;
      Color        : HAL.Bitmap.Bitmap_Color := Default_Bar_Color;
      Track        : HAL.Bitmap.Bitmap_Color := Default_Track_Color;
      Border       : HAL.Bitmap.Bitmap_Color := Default_Border_Color;
      Show_Percent : Boolean                 := True)
   is
      Inside : constant HAL.Bitmap.Rect := Draw_Track (Rect, Track, Border);
      Filled : Natural                  := 0;

      --  Whole percent done, rounded down so that 100% means finished
      Percent : constant Long_Long_Integer :=
        (if Maximum > 0 and then Value > 0 then
           Long_Long_Integer'Min (Value, Maximum) * 100 / Maximum
         else 0);
      Image : constant String := Percent'Image;   --  Has a leading space
      Text  : constant String := Image (Image'First + 1 .. Image'Last) & "%";

      --  The largest font that leaves a pixel above and below the text
      function Label_Font return BMP_Font is
        (if BMP_Fonts.Char_Height (Font16x24) + 2 <= Inside.Height then
           Font16x24
         elsif BMP_Fonts.Char_Height (Font12x12) + 2 <= Inside.Height then
           Font12x12
         else Font8x8);
   begin
      if Maximum > 0 and then Value > 0 then
         --  Value is at most 2**63 and Width at most a few hundred, so
         --  dividing first keeps the product in range for any file size
         Filled :=
           Natural
             (Long_Long_Integer (Inside.Width) *
              (Long_Long_Integer'Min (Value, Maximum) * 1_000 / Maximum) /
              1_000);
      end if;

      if Filled > 0 and then Inside.Height > 0 then
         Draw_Rectangle
           ((Position => Inside.Position, Width => Filled,
             Height   => Inside.Height),
            Color);
      end if;

      if Show_Percent then
         Draw_Label
           (Inside, Text, Label_Font, Split => Inside.Position.X + Filled,
            Left_Color                      => Track, Right_Color => White);
      end if;
   end Draw_Progress_Bar;

   -----------------------
   -- Draw_Activity_Bar --
   -----------------------

   procedure Draw_Activity_Bar
     (Rect   : HAL.Bitmap.Rect; Step : Natural;
      Color  : HAL.Bitmap.Bitmap_Color := Default_Bar_Color;
      Track  : HAL.Bitmap.Bitmap_Color := Default_Track_Color;
      Border : HAL.Bitmap.Bitmap_Color := Default_Border_Color)
   is
      Inside : constant HAL.Bitmap.Rect := Draw_Track (Rect, Track, Border);
      Block  : constant Natural         := Natural'Max (Inside.Width / 4, 1);

      --  The block enters from the left edge and leaves past the right one,
      --  so its left side runs from -Block to Width
      Left  : constant Integer := Step mod (Inside.Width + Block) - Block;
      First : constant Natural := Natural'Max (Left, 0);
      Last  : constant Natural :=
        Natural'Min (Left + Block, Inside.Width);   --  one past the end
   begin
      if Inside.Width > 0 and then Last > First then
         Draw_Rectangle
           ((Position => (Inside.Position.X + First, Inside.Position.Y),
             Width    => Last - First, Height => Inside.Height),
            Color);
      end if;
   end Draw_Activity_Bar;

   --------------
   -- Cursor_Y --
   --------------

   function Cursor_Y return Natural is (Current_Y);

   -----------------
   -- Line_Height --
   -----------------

   function Line_Height return Natural is (Char_Height + Height_Margin);

   ------------------
   -- Screen_Width --
   ------------------

   function Screen_Width return Natural is
   begin
      Check_Initialized;
      return Display.Width;
   end Screen_Width;

   ----------------
   -- Text_Width --
   ----------------

   function Text_Width (Text : String) return Natural is
     (Width_Of (Text, Current_Font));

   -----------------
   -- MeasureText --
   -----------------
   function MeasureText (Text : String; Font : BMP_Fonts.BMP_Font) return Size
   is
   begin
      return (Width_Of (Text, Font), BMP_Fonts.Char_Height (Font));
   end MeasureText;

end GUI;
