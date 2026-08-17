function song_detector_gui()
    
    recorded_y = []; 
    recorded_fs = 44100;

    %loading
    try
        db = load('song_fingerprints.mat');
        db_status_text = sprintf('System Ready: %d songs loaded.', length(db.song_db));
        loaded_database = db.song_db; 
    catch
        db_status_text = 'Warning: song_fingerprints.mat not found. Run database builder first.';
        loaded_database = [];
    end

    %GUI LAYOUT
   fig = uifigure('Name', 'Song Recognition System', 'Position', [100 100 900 650], 'Color', 'white');

    uilabel(fig, 'Text', db_status_text, 'Position', [20 620 400 22], 'FontWeight', 'bold', 'FontColor', [0 0.5 0]);

    
   panel_query = uipanel(fig, 'Title', 'Live Query (Zone 2)', 'Position', [20 370 300 240], 'BackgroundColor', [0.95 0.95 0.95]);
   btn_record = uibutton(panel_query, 'Text', 'Record (5 Sec)', 'Icon', 'mic_icon.png', 'Position', [15 170 140 35], 'ButtonPushedFcn', @run_record);
    btn_play = uibutton(panel_query, 'Text', 'Play Recording', 'Icon', 'play_icon.png', 'Position', [15 120 140 35], 'ButtonPushedFcn', @run_play);
    btn_analyze = uibutton(panel_query, 'Text', 'Extract & Match', 'Icon', 'tick_icon.png', 'Position', [15 70 140 35], 'ButtonPushedFcn', @run_analyze);
    text_status = uilabel(panel_query, 'Text', 'Status: Waiting for input...', 'Position', [15 20 250 22]);

    panel_results = uipanel(fig, 'Title', 'Search Results (Zone 3)', 'Position', [20 80 300 280], 'BackgroundColor', [0.95 0.95 0.95]);
    uilabel(panel_results, 'Text', 'Identified Song:', 'Position', [15 220 100 22], 'FontWeight', 'bold');
    text_title = uilabel(panel_results, 'Text', 'Title: --', 'Position', [15 190 250 22]);
    text_artist = uilabel(panel_results, 'Text', 'Artist: --', 'Position', [15 160 250 22]);
    uilabel(panel_results, 'Text', 'Similar Songs:', 'Position', [15 120 100 22], 'FontWeight', 'bold');
    list_similar = uilistbox(panel_results, 'Items', {'--', '--', '--'}, 'Position', [15 15 250 100]);

    tab_group = uitabgroup(fig, 'Position', [340 20 540 610]);

    tab_input = uitab(tab_group, 'Title', 'Input Signal');
    axis_wave = uiaxes(tab_input, 'Position', [10 320 500 240], 'Color', 'black');
    title(axis_wave, 'Live Audio Waveform');
    
    axis_spec_in = uiaxes(tab_input, 'Position', [10 20 500 280]);
    title(axis_spec_in, 'Live Input Spectrogram');

    tab_compare = uitab(tab_group, 'Title', 'Comparison');
    axis_comp_in = uiaxes(tab_compare, 'Position', [10 320 500 240]);
    title(axis_comp_in, 'Live Fingerprint (Constellation)');
    axis_comp_match = uiaxes(tab_compare, 'Position', [10 20 500 280]);
    title(axis_comp_match, 'Matched Fingerprint (Constellation)');

    tab_super = uitab(tab_group, 'Title', 'Superimposed Match');
    axis_super = uiaxes(tab_super, 'Position', [10 20 500 540]);
    title(axis_super, 'Superimposed (Red=Live, Blue=Database Match)');

    % Callback
    function run_record(~, ~)
        text_status.Text = 'Status: Recording (Speak now!)...';
        drawnow; 
        
        recObj = audiorecorder(recorded_fs, 16, 1, 1);
        recordblocking(recObj, 5); 
        recorded_y = getaudiodata(recObj);
        
        t = (0:length(recorded_y)-1)/recorded_fs;
        plot(axis_wave, t, recorded_y);
        
        text_status.Text = 'Status: Audio Captured';
        tab_group.SelectedTab = tab_input;
    end

    %plays recoreded audio
    function run_play(~, ~)
        if isempty(recorded_y)
            uialert(fig, 'No audio recorded! Click Record first.', 'Error');
            return;
        end
        text_status.Text = 'Status: Playing Audio...';
        drawnow;
        sound(recorded_y, recorded_fs);
    end

    function run_analyze(~, ~)
        if isempty(loaded_database)
            uialert(fig, 'Database not loaded!', 'Error');
            return;
        end
        if isempty(recorded_y)
            uialert(fig, 'No audio recorded! Click Record first.', 'Error');
            return;
        end
        
        text_status.Text = 'Status: Processing STFT & Matching...';
        drawnow;
        
        %downsampling
        target_fs = 8000;
        recorded_y_resampled = resample(recorded_y, target_fs, recorded_fs);
        
        win = hamming(1024);
        noverlap = 512;
        nfft = 1024;
        [S_live, F_live, T_live] = spectrogram(recorded_y_resampled, win, noverlap, nfft, target_fs);
        amp_live = abs(S_live);
        
        %peaks per frame is 3
        num_peaks_per_frame = 3;
        f_idx_live = [];
        t_idx_live = [];
        
        for c = 1:size(amp_live, 2)
            frame_data = amp_live(:, c);
            [~, sorted_idx] = sort(frame_data, 'descend');
            
            f_idx_live = [f_idx_live; sorted_idx(1:num_peaks_per_frame)];
            t_idx_live = [t_idx_live; repmat(c, num_peaks_per_frame, 1)];
        end
        
        total_songs = length(loaded_database);
        
        scores = zeros(total_songs, 1);
        
        total_songs = length(loaded_database);
        scores = zeros(total_songs, 1);
        
        for k = 1:total_songs
            db_fp = loaded_database(k).fingerprint; 
            if isempty(db_fp)
                continue;
            end
            db_t = db_fp(:, 1);
            db_f = db_fp(:, 2);
            
            offsets = [];
            % Compare live frequencies to database
            for p = 1:length(f_idx_live)
                f_cur = f_idx_live(p);
                t_cur = t_idx_live(p);
                
                % Find all places in this db song where this frequency occurs
                match_idx = find(db_f == f_cur);
                
                if ~isempty(match_idx)
                    % Calculate time shift
                    t_diff = db_t(match_idx) - t_cur;
                    offsets = [offsets; t_diff];
                end
            end
            
           
            % cluster of the exact same time offset
            if ~isempty(offsets)
                [~, max_count] = mode(offsets); % max_count is the score
                scores(k) = max_count;
            else
                scores(k) = 0;
            end
        end
        
        [ranked_scores, rank_indices] = sort(scores, 'descend');
        
        minimum_score = 25;
        
        if ranked_scores(1) < minimum_score
            text_title.Text = 'Title: No Match';
            text_artist.Text = 'Artist: --';
            list_similar.Items = {'--'};
            
            cla(axis_comp_match);
            cla(axis_super);
            
            text_status.Text = 'Status: Unrecognized Audio';
            tab_group.SelectedTab = tab_compare;
        else
            best_idx = rank_indices(1);
            best_song = loaded_database(best_idx);
            db_matched_fp = best_song.fingerprint;
            
            text_title.Text = ['Title: ', best_song.title];
            text_artist.Text = ['Artist: ', best_song.artist];
            
            similar_items = {};
            for m = 2:min(4, total_songs)
                sim_song = loaded_database(rank_indices(m));
                similar_items{end+1} = sprintf('%s - %s (Score: %d)', sim_song.artist, sim_song.title, ranked_scores(m));
            end
            list_similar.Items = similar_items;
            
            imagesc(axis_spec_in, T_live, F_live, 20*log10(amp_live));
            set(axis_spec_in, 'YDir', 'normal');
            colormap(axis_spec_in, jet);
            
            scatter(axis_comp_in, t_idx_live, f_idx_live, 10, 'r', 'filled');
            scatter(axis_comp_match, db_matched_fp(:,1), db_matched_fp(:,2), 10, 'b', 'filled');
            
            hold(axis_super, 'off'); 
            scatter(axis_super, db_matched_fp(:,1), db_matched_fp(:,2), 30, 'b', 'o'); 
            hold(axis_super, 'on');
            scatter(axis_super, t_idx_live, f_idx_live, 15, 'r', 'filled'); 
            hold(axis_super, 'off');
            
            text_status.Text = 'Status: Match Complete!';
            tab_group.SelectedTab = tab_super;
        end
    end
end