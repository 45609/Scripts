//+------------------------------------------------------------------+
//|                                                      TPO_Profile |
//|       Mozilla Public License 2.0 at https://mozilla.org/MPL/2.0/ |
//+------------------------------------------------------------------+
#property copyright "Original pinescript: © Edward , Modifications mql5: © algorembrant"
#property link      "https://github.com/45609/Scripts"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--- Main Settings
input ENUM_TIMEFRAMES InpPeriod = PERIOD_D1;       // Profile Period
input int             InpBarsNb = 100;             // Row Size (10-500)
input double          InpWidthPct = 30.0;          // Profile Width %
input double          InpVaPct = 70.0;             // Value Area %

//--- Initial Balance Settings
input bool   InpShowIB = true;                     // Show IB
input bool   InpExtendIB = false;                  // Extend IB Lines
input color  InpIbColor = clrMediumSeaGreen;       // IB Color
input color  InpIbLineColor = clrGray;             // IB Line Color
input int    InpIbWidth = 2;                       // IB Width
input string InpIbStartTime = "09:00";             // IB Start Time (Broker Time)
input string InpIbEndTime = "10:00";               // IB End Time (Broker Time)

//--- Single Prints Settings
input bool   InpShowSingles = true;                // Show Single Prints
input bool   InpExtendSingles = true;              // Extend Single Prints
input color  InpSinglesColor = clrWhite;           // Single Prints Color

//--- Profile Style
input bool   InpCalcVA = true;                     // Calculate Value Area
input bool   InpShowPOC = true;                    // Show POC Line
input bool   InpShowVALines = true;                // Show VA Lines
input bool   InpShowVABg = true;                   // Show VA Background
input color  InpProfileColor = clrGray;            // Profile Color
input color  InpPocColor = clrRed;                 // POC Color
input int    InpPocWidth = 2;                      // POC Width
input ENUM_LINE_STYLE InpPocStyle = STYLE_SOLID;   // POC Line Style
input color  InpVaColor = clrDodgerBlue;           // VA Line Color
input color  InpVaBgColor = clrLightBlue;          // VA Background Color
input ENUM_LINE_STYLE InpVaStyle = STYLE_DASH;     // VA Line Style

//--- Global Variables
string prefix = "TPO_";
datetime last_calculated_time = 0;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
  {
   ObjectsDeleteAll(0, prefix);
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, prefix);
  }

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
  {
   ArraySetAsSeries(time, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   
   if(rates_total < 2) return 0;

   // Start processing from where we left off (minus 1 to update current active period)
   int start_idx = (prev_calculated > 0) ? rates_total - prev_calculated : rates_total - 1;
   if(start_idx >= rates_total) start_idx = rates_total - 1;

   datetime current_period_start = 0;
   int period_start_idx = -1;
   
   double p_high = -1.0, p_low = 9999999.0;
   double ib_high = -1.0, ib_low = 9999999.0;
   
   for(int i = start_idx; i >= 0; i--)
     {
      datetime bar_time = time[i];
      datetime period_time = iTime(Symbol(), InpPeriod, iBarShift(Symbol(), InpPeriod, bar_time));
      
      // Period Change detected
      if(period_time != current_period_start)
        {
         if(current_period_start != 0 && period_start_idx != -1)
           {
             // Draw previous completed period
             DrawTPOProfile(period_start_idx, i + 1, current_period_start, time[i+1], p_high, p_low, ib_high, ib_low, time, high, low, false);
           }
         // Reset for new period
         current_period_start = period_time;
         period_start_idx = i;
         p_high = high[i];
         p_low = low[i];
         ib_high = -1.0;
         ib_low = 9999999.0;
        }
      
      // Accumulate High/Low
      if(high[i] > p_high) p_high = high[i];
      if(low[i] < p_low) p_low = low[i];
      
      // Check IB Time
      MqlDateTime dt;
      TimeToStruct(bar_time, dt);
      string time_str = StringFormat("%02d:%02d", dt.hour, dt.min);
      if(time_str >= InpIbStartTime && time_str < InpIbEndTime)
        {
         if(high[i] > ib_high) ib_high = high[i];
         if(low[i] < ib_low || ib_low == 9999999.0) ib_low = low[i];
        }
        
      // If we are on the very last bar (live bar), draw the live profile
      if(i == 0)
        {
         ObjectsDeleteAll(0, prefix + "LIVE_"); // Clear previous live draw
         DrawTPOProfile(period_start_idx, 0, current_period_start, time[0], p_high, p_low, ib_high, ib_low, time, high, low, true);
        }
     }

   return(rates_total);
  }

//+------------------------------------------------------------------+
//| Helper: Draw the TPO Profile                                     |
//+------------------------------------------------------------------+
void DrawTPOProfile(int start_idx, int end_idx, datetime start_t, datetime end_t, double max_h, double min_l, double ib_h, double ib_l, const datetime &time[], const double &high[], const double &low[], bool is_live)
  {
   if(start_idx == end_idx) return; // Need at least 1 bar
   
   string pfx = prefix + (is_live ? "LIVE_" : TimeToString(start_t) + "_");
   
   double box_height = (max_h - min_l) / InpBarsNb;
   if(box_height == 0) box_height = SymbolInfoDouble(Symbol(), SYMBOL_POINT);
   
   int row_scores[];
   ArrayResize(row_scores, InpBarsNb);
   ArrayInitialize(row_scores, 0);
   
   int total_time_tpo = 0;
   int max_time_score = 0;
   double poc_price = 0.0;
   int poc_index = 0;
   
   double current_h = max_h;
   
   // 1. Calculate Scores per Row
   for(int i = 0; i < InpBarsNb; i++)
     {
      double current_l = current_h - box_height;
      int score = 0;
      
      for(int j = start_idx; j >= end_idx; j--)
        {
         double b_high = high[j];
         double b_low = low[j];
         bool in_bar = (b_high <= current_h && b_high >= current_l) || 
                       (b_low <= current_h && b_low >= current_l) || 
                       (b_high > current_h && b_low < current_l);
         if(in_bar) score++;
        }
        
      row_scores[i] = score;
      total_time_tpo += score;
      
      if(score > max_time_score)
        {
         max_time_score = score;
         poc_price = current_h - (box_height / 2.0);
         poc_index = i;
        }
        
      current_h -= box_height;
     }
     
   // 2. Calculate Value Area (VA)
   double vah_price = 0, val_price = 0;
   if(InpCalcVA && max_time_score > 0)
     {
      double target_time = total_time_tpo * (InpVaPct / 100.0);
      int current_va_time = max_time_score;
      int up_idx = poc_index - 1;
      int dn_idx = poc_index + 1;
      
      while(current_va_time < target_time)
        {
         int vol_up = (up_idx >= 0) ? row_scores[up_idx] : 0;
         int vol_dn = (dn_idx < InpBarsNb) ? row_scores[dn_idx] : 0;
         
         if(vol_up == 0 && vol_dn == 0) break;
         
         if(vol_up >= vol_dn)
           {
            current_va_time += vol_up;
            up_idx--;
           }
         else
           {
            current_va_time += vol_dn;
            dn_idx++;
           }
        }
      vah_price = max_h - ((up_idx + 1) * box_height);
      val_price = max_h - (dn_idx * box_height);
     }

   // Calculate time scaling
   int period_seconds = PeriodSeconds(InpPeriod);
   double time_per_score = 0;
   if(max_time_score > 0)
     {
      time_per_score = (period_seconds * (InpWidthPct / 100.0)) / max_time_score;
     }

   // 3. Draw Profile Outline / Bars (Using Horizontal Lines)
   current_h = max_h;
   for(int i = 0; i < InpBarsNb; i++)
     {
      int sc = row_scores[i];
      if(sc > 0)
        {
         datetime bar_end_time = start_t + (datetime)MathRound(sc * time_per_score);
         string obj_name = pfx + "TPO_" + IntegerToString(i);
         ObjectCreate(0, obj_name, OBJ_TREND, 0, start_t, current_h - (box_height/2), bar_end_time, current_h - (box_height/2));
         ObjectSetInteger(0, obj_name, OBJPROP_COLOR, InpProfileColor);
         ObjectSetInteger(0, obj_name, OBJPROP_RAY_RIGHT, false);
         ObjectSetInteger(0, obj_name, OBJPROP_WIDTH, 1);
        }
        
      // Single Prints
      if(InpShowSingles && sc == 1 && i != 0 && i != InpBarsNb-1)
        {
         datetime sp_end = InpExtendSingles ? start_t + period_seconds : start_t + (datetime)MathRound(time_per_score);
         string sp_name = pfx + "SP_" + IntegerToString(i);
         ObjectCreate(0, sp_name, OBJ_RECTANGLE, 0, start_t, current_h, sp_end, current_h - box_height);
         ObjectSetInteger(0, sp_name, OBJPROP_COLOR, InpSinglesColor);
         ObjectSetInteger(0, sp_name, OBJPROP_BACK, true);
         ObjectSetInteger(0, sp_name, OBJPROP_FILL, true);
        }
        
      current_h -= box_height;
     }

   datetime end_draw_time = start_t + period_seconds;

   // 4. Draw VA Background
   if(InpShowVABg && vah_price > 0 && val_price > 0)
     {
      string bg_name = pfx + "VABG";
      ObjectCreate(0, bg_name, OBJ_RECTANGLE, 0, start_t, vah_price, end_draw_time, val_price);
      ObjectSetInteger(0, bg_name, OBJPROP_COLOR, InpVaBgColor);
      ObjectSetInteger(0, bg_name, OBJPROP_BACK, true);
      ObjectSetInteger(0, bg_name, OBJPROP_FILL, true);
     }

   // 5. Draw POC and VA Lines
   if(InpShowPOC && poc_price > 0)
     {
      string poc_name = pfx + "POC";
      ObjectCreate(0, poc_name, OBJ_TREND, 0, start_t, poc_price, end_draw_time, poc_price);
      ObjectSetInteger(0, poc_name, OBJPROP_COLOR, InpPocColor);
      ObjectSetInteger(0, poc_name, OBJPROP_STYLE, InpPocStyle);
      ObjectSetInteger(0, poc_name, OBJPROP_WIDTH, InpPocWidth);
      ObjectSetInteger(0, poc_name, OBJPROP_RAY_RIGHT, false);
     }
     
   if(InpShowVALines && vah_price > 0 && val_price > 0)
     {
      string vah_name = pfx + "VAH";
      string val_name = pfx + "VAL";
      ObjectCreate(0, vah_name, OBJ_TREND, 0, start_t, vah_price, end_draw_time, vah_price);
      ObjectSetInteger(0, vah_name, OBJPROP_COLOR, InpVaColor);
      ObjectSetInteger(0, vah_name, OBJPROP_STYLE, InpVaStyle);
      ObjectSetInteger(0, vah_name, OBJPROP_RAY_RIGHT, false);
      
      ObjectCreate(0, val_name, OBJ_TREND, 0, start_t, val_price, end_draw_time, val_price);
      ObjectSetInteger(0, val_name, OBJPROP_COLOR, InpVaColor);
      ObjectSetInteger(0, val_name, OBJPROP_STYLE, InpVaStyle);
      ObjectSetInteger(0, val_name, OBJPROP_RAY_RIGHT, false);
     }

   // 6. Draw IB Lines
   if(InpShowIB && ib_h > -1.0)
     {
      string ib_vert = pfx + "IB_VERT";
      ObjectCreate(0, ib_vert, OBJ_TREND, 0, start_t, ib_h, start_t, ib_l);
      ObjectSetInteger(0, ib_vert, OBJPROP_COLOR, InpIbColor);
      ObjectSetInteger(0, ib_vert, OBJPROP_WIDTH, InpIbWidth);
      ObjectSetInteger(0, ib_vert, OBJPROP_RAY_RIGHT, false);
      
      if(InpExtendIB)
        {
         string ib_ext_h = pfx + "IB_EXT_H";
         string ib_ext_l = pfx + "IB_EXT_L";
         
         ObjectCreate(0, ib_ext_h, OBJ_TREND, 0, start_t, ib_h, end_draw_time, ib_h);
         ObjectSetInteger(0, ib_ext_h, OBJPROP_COLOR, InpIbLineColor);
         ObjectSetInteger(0, ib_ext_h, OBJPROP_STYLE, STYLE_DOT);
         ObjectSetInteger(0, ib_ext_h, OBJPROP_RAY_RIGHT, false);
         
         ObjectCreate(0, ib_ext_l, OBJ_TREND, 0, start_t, ib_l, end_draw_time, ib_l);
         ObjectSetInteger(0, ib_ext_l, OBJPROP_COLOR, InpIbLineColor);
         ObjectSetInteger(0, ib_ext_l, OBJPROP_STYLE, STYLE_DOT);
         ObjectSetInteger(0, ib_ext_l, OBJPROP_RAY_RIGHT, false);
        }
     }
  }
//+------------------------------------------------------------------+