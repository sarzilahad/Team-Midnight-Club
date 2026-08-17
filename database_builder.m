folder_path = '.';
audio_files = dir(fullfile(folder_path, '*.wav'));

if isempty(audio_files)
    disp('Error: No .wav files found.');
    return;
end

song_db = struct('id', {}, 'title', {}, 'artist', {}, 'fingerprint', {});

for i = 1:length(audio_files)
    file_name = audio_files(i).name;
    full_path = fullfile(folder_path, file_name);
    
    [y, fs] = audioread(full_path);
    if size(y, 2) > 1
        y = mean(y, 2); % Convert to mono
    end
    
    % downsampling of the original songa
    target_fs = 8000;
    y = resample(y, target_fs, fs);
    fs = target_fs; 
    
    win = hamming(1024);
    noverlap = 512;
    nfft = 1024;
    [S, F, T] = spectrogram(y, win, noverlap, nfft, fs);
    amp = abs(S);
    
    % 3 peaks per frame 
    num_peaks_per_frame = 3; 
    fp = [];
    
    for c = 1:size(amp, 2)
        frame_data = amp(:, c);
        [~, sorted_idx] = sort(frame_data, 'descend');
        
        f_indices = sorted_idx(1:num_peaks_per_frame);
        t_indices = repmat(c, num_peaks_per_frame, 1);
        
        fp = [fp; [t_indices, f_indices]];
    end
    
    clean_name = replace(file_name, '.wav', '');
    name_parts = split(clean_name, '-');
    
    song_db(i).id = i;
    song_db(i).fingerprint = fp;
    
    % Safe naming
    if length(name_parts) >= 2
        song_db(i).title = strtrim(name_parts{1}); 
        song_db(i).artist = strtrim(name_parts{2}); 
    else
        % If no hyphen, make the whole file name as title
        song_db(i).title = strtrim(name_parts{1}); 
        song_db(i).artist = 'Unknown Artist';
    end
end

save('song_fingerprints.mat', 'song_db');
disp('Success!');