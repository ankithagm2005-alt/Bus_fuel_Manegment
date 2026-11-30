/**
 * Date & Time Utilities for Indian Standard Time (IST - Asia/Kolkata)
 * Ensures consistent DD-MM-YYYY and HH:MM:SS AM/PM display across GMU Fleet System
 */

const TIME_ZONE = 'Asia/Kolkata';

/**
 * Safely parses any input (ISO string, naive DB timestamp, timestamp number, Date object)
 * into a valid JavaScript Date object without double-offsetting.
 */
export function parseToDate(input) {
  if (!input) return null;
  if (input instanceof Date) return isNaN(input.getTime()) ? null : input;

  let str = String(input).trim();
  if (!str) return null;

  // Handle standard 'YYYY-MM-DD HH:mm:ss' from legacy DB strings
  if (/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}/.test(str)) {
    str = str.replace(' ', 'T');
  }

  // If there is no timezone indicator (no 'Z' and no +05:30 offset), assume UTC
  // because the backend stores canonical UTC timestamps in database
  if (!str.endsWith('Z') && !/[+-]\d{2}:?\d{2}$/.test(str)) {
    str += 'Z';
  }

  const date = new Date(str);
  return isNaN(date.getTime()) ? null : date;
}

/**
 * Formats a timestamp into Bengaluru Date: DD-MM-YYYY
 * @param {string|Date} input 
 * @returns {string} e.g. "24-11-2026"
 */
export function formatDateIST(input) {
  const date = parseToDate(input);
  if (!date) return '—';

  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone: TIME_ZONE,
    day: '2-digit',
    month: '2-digit',
    year: 'numeric'
  }).formatToParts(date);

  const getPart = (type) => parts.find((p) => p.type === type)?.value || '';
  return `${getPart('day')}-${getPart('month')}-${getPart('year')}`;
}

/**
 * Formats a timestamp into Bengaluru Time: HH:MM:SS AM/PM (or HH:MM AM/PM)
 * @param {string|Date} input 
 * @param {boolean} includeSeconds 
 * @returns {string} e.g. "06:47:05 PM"
 */
export function formatTimeIST(input, includeSeconds = true) {
  const date = parseToDate(input);
  if (!date) return '—';

  const options = {
    timeZone: TIME_ZONE,
    hour: '2-digit',
    minute: '2-digit',
    hour12: true
  };
  if (includeSeconds) {
    options.second = '2-digit';
  }

  const parts = new Intl.DateTimeFormat('en-GB', options).formatToParts(date);

  const getPart = (type) => parts.find((p) => p.type === type)?.value || '';
  const hour = getPart('hour');
  const minute = getPart('minute');
  const second = getPart('second');
  const dayPeriod = (getPart('dayPeriod') || '').toUpperCase();

  if (includeSeconds) {
    return `${hour}:${minute}:${second} ${dayPeriod}`;
  }
  return `${hour}:${minute} ${dayPeriod}`;
}

/**
 * Formats a timestamp into full Bengaluru Date & Time: DD-MM-YYYY HH:MM:SS AM/PM
 * @param {string|Date} input 
 * @param {boolean} includeSeconds 
 * @returns {string} e.g. "24-11-2026 06:47:05 PM"
 */
export function formatDateTimeIST(input, includeSeconds = true) {
  const date = parseToDate(input);
  if (!date) return '—';
  return `${formatDateIST(date)} ${formatTimeIST(date, includeSeconds)}`;
}

/**
 * Returns current real-time Bengaluru date string: DD-MM-YYYY
 */
export function getCurrentISTDate() {
  return formatDateIST(new Date());
}

/**
 * Returns current real-time Bengaluru datetime string: DD-MM-YYYY HH:MM:SS AM/PM
 */
export function getCurrentISTDateTime(includeSeconds = true) {
  return formatDateTimeIST(new Date(), includeSeconds);
}
