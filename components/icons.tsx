import React from 'react';

const iconProps = {
  viewBox: "0 0 24 24",
  fill: "none",
  stroke: "currentColor",
  strokeWidth: "2",
  strokeLinecap: "round",
  strokeLinejoin: "round",
} as const;

export const EzzyLogo: React.FC<{ className?: string }> = ({ className }) => (
    <img 
        src="data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAARgAAAEGCAYAAADrI0pLAAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAACxMAAAsTAQCanBgAAEV/SURBVHhe7Z0HgFzF1gbv6wGCIiBCURRFEBVEgYBAEBERUUT0iCAiIkpEFEf0jIqAIJrRBFFFEVwQFAQRQRQkCIKAIO//7+zsnZmd3Znd2d29/by/5M3M/Wl2Z2d2d2Z3dmd21+5LgGfEIfkEIE8hYcT9/uT3P4/p81P//rVf/v8n/+71f/z9v/+bS0t/tH7++df9j3++6+s///bf/v+n/t1f39r6z+5+5rV//dd/+uN//uVvL/3j8vff+3V/f/3DHz/8x8df/vWPb/328/++9b/87p/+7+2/+9Gv/v/Pf/vD737475d+fec/vvfLv/6rT3/9o9//v8v//+Fv/u2Nf/7w4u/++Z+//LdP/+1//87q85/+78d/f+b1Tz7+97f/81t/ef6lX/73/i/+9R9/849/+f/++tLXP/3rF7/42x//9V8+/s/PPvjnf/3573/9z9/87/1/86c/+tvPfvbvL3/217//9Vd+/ddffvY/Pv3Zn/7813/9n599+J9fevxvXv7sf//+53/56d9//b+f/dRfX/vov3/96T/+75988D8vffwvL338rz/68D8/+dRfXv74X1766D/+8OMP/PWXP/bXl77y9z/+0D9/8tG/vfSRv7/8kYf+/eXf/va3H/jHpx7929N/+/uXHvnb03/7+6ce+dvTf/v7lx7529N/+9/v/tuf/Pa/v/3tD/z9+d/+x9v/8c/vfvf73/7oB//y/D/+8R/+/r+/+fEf/vev//j7f/7m4x/+96//+Pt//ubjn/ztz3/+b5//25//7N+e/+3PP/Zvz/3tc3/73P/e3D/3tc/97XP/e3P/3Nc+97fP/e3N/XNf+9zffvfnv/uDP//dP/nZP//dP/vBP//dD/78d//kZ//8d//sB//8d//swX/++5/+8D//4+//8Q9//Pvf//E//+A///EPf/z7X//xP//gP//x73/9x//8g//85//+5T//8e9//vO///nP//3Lf/7j3//85//+5T//8e/+9Q9/+Pe/+sM//v3P//WHf/z7n/3VD//49z/7qx/849//7K9+8I9//7O/+sE///3P/uoHf/z7X//VD//49z/91Q/++Pc//dUP/vj3v/3VD//49z/91Q/++Pc//dUP/vj3v/3VD//49z/91Q/++Pc//dUP/vj3v/3Vj/7kY2Wz2eA14JlwCHkI2Ww2vAY8Ew4hDyGbzYTXgGfCIeQhZLN58M8hQ4YMGYwZM2YYPHiwIUkDGDJkMP7JT36iy04u/Nlnn23IkCGDccqUKXPnnHOMbrn01FPTvXv3dt+++27b3Nyc3r1725IlS/bLL79s165d21xcnB49etgPP/ywLV261B49etRuvPFGa5s2bbr00kvbvXv3bnFxcXrs2LFz585tW7duXfv27du33367nTt3biNHjuwLL7xg796924wZM/bll19ur7/+ur17924TJkzYhg0bdv755/e+ffv27Nq1y44ePboNGza0gwcP7gsvvLB77rnnhg4d2lJmzpxp5eXlJk6c2BJJkyYN+PTTT5usWbMaLly4YFJTU5uBAwfa3Llzbfny5SZPnmwLFy60GTNmmJycHLN161bz9NNPm7NnzzZp0iRjY2MzKSlJbNq0ycTERHPy5Mk2a9bMjBo1yh49erRp06bZsmXLzK5du8zVq1ft1KlTZr169fbo0aNmY2Nz8ODBpkwmY0pLS7O1a9easWPH2okTJ0z29vbMz89v165dNmXKlGbx4sV26dKlXbt2zemnn24zZ860tWvX---"
    />
);

export const TruckIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <rect x="1" y="3" width="15" height="13"></rect>
    <polygon points="16 8 20 8 23 11 23 16 16 16 16 8"></polygon>
    <circle cx="5.5" cy="18.5" r="2.5"></circle>
    <circle cx="18.5" cy="18.5" r="2.5"></circle>
  </svg>
);

export const MapPinIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <path d="M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0 1 18 0z"></path>
    <circle cx="12" cy="10" r="3"></circle>
  </svg>
);

export const ClockIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <circle cx="12" cy="12" r="10"></circle>
    <polyline points="12 6 12 12 16 14"></polyline>
  </svg>
);

export const PackageIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <line x1="16.5" y1="9.4" x2="7.5" y2="4.21"></line>
    <path d="M21 16V8a2 2 0 0 0-1-1.73l-7-4a2 2 0 0 0-2 0l-7 4A2 2 0 0 0 3 8v8a2 2 0 0 0 1 1.73l7 4a2 2 0 0 0 2 0l7-4A2 2 0 0 0 21 16z"></path>
    <polyline points="3.27 6.96 12 12.01 20.73 6.96"></polyline>
    <line x1="12" y1="22.08" x2="12" y2="12"></line>
  </svg>
);

export const UserIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"></path>
    <circle cx="12" cy="7" r="4"></circle>
  </svg>
);

export const PlayCircleIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <circle cx="12" cy="12" r="10"></circle>
    <polygon points="10 8 16 12 10 16 10 8"></polygon>
  </svg>
);

export const CheckCircleIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"></path>
    <polyline points="22 4 12 14.01 9 11.01"></polyline>
  </svg>
);

export const XCircleIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <circle cx="12" cy="12" r="10"></circle>
    <line x1="15" y1="9" x2="9" y2="15"></line>
    <line x1="9" y1="9" x2="15" y2="15"></line>
  </svg>
);

export const CalendarIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <rect x="3" y="4" width="18" height="18" rx="2" ry="2"></rect>
    <line x1="16" y1="2" x2="16" y2="6"></line>
    <line x1="8" y1="2" x2="8" y2="6"></line>
    <line x1="3" y1="10" x2="21" y2="10"></line>
  </svg>
);

export const CameraIcon: React.FC<{ className?: string }> = ({ className }) => (
  <svg {...iconProps} className={className}>
    <path d="M23 19a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h4l2-3h6l2 3h4a2 2 0 0 1 2 2z"></path>
    <circle cx="12" cy="13" r="4"></circle>
  </svg>
);
