package FTP is

   --  Mounts the SD card and starts FTP service.
   procedure Start;

   --  Transfer state. We use this for displaying activity on the UI
   type Transfer_Kind is (None, Upload, Download);

   Disk_Mounted : Boolean := False with
      Atomic;

      -- The current file transfer.
   Transfer : Transfer_Kind := None with
      Atomic;
   Bytes_Done : Natural := 0 with
      Atomic;
      -- this is 0 if uploading or size is unknown
   Bytes_Total : Natural := 0 with
      Atomic;

      --  The name of the file being transferred
   Max_Name_Length : constant := 64;

   -- Trims file and appends ... if its too long to show on UI
   function File_Name return String;

   --  Bool indicated if a client is connected. we use this to displayed the status on the UI
   Client_Connected : Boolean := False with
      Atomic;
   function Client_Address return String;
   function Client_User return String;

end FTP;
